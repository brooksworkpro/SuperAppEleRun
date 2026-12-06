import AVFoundation
import CoreLocation
import Foundation
import Observation

/// Continuous field tests use the same background location session as workouts.
/// No pauses, training-plan changes, workout exports or activity rewards.
@MainActor @Observable
final class FieldTestRuntime {
    enum Phase: Equatable { case ready, locating, countdown, running, finished, aborted }
    private(set) var phase: Phase = .ready
    private(set) var elapsed: Double = 0
    private(set) var finishedAt: Date?
    private(set) var startedAt: Date?
    private(set) var gpsMeters: Double = 0
    private(set) var interruption: String?
    private(set) var finalizingDistance = false
    private(set) var measurementIssue: String?
    private(set) var hasAccurateFix = false
    private(set) var countdown = 3
    private(set) var lowerConfidence = false
    private(set) var gpsGapSeconds: Double = 0
    private(set) var pedometerMeters: Double = 0
    let kind: FieldTestKind
    let gps = WorkoutGPS()
    private let motion = FieldTestPedometer()
    private let finishAlert = WorkoutAlerts()
    private let mileMeters = 1609.344
    private var acquisitionUptime: TimeInterval?
    private var countdownDeadline: TimeInterval?
    private var countdownEndDate: Date?
    private var startUptime: TimeInterval?
    private var lastPreciseDate: Date?
    private var lastLocation: CLLocation?
    private var requestedAt: Date?
    private var timer: Task<Void, Never>?
    private var processing: Task<Void, Never>?
    private var pending: [(location: CLLocation, gap: Bool)] = []
    private var gapBeforeNextFix = false
    private var unmeasuredSeconds: Double = 0
    private var generation = UUID()
    private var finishSignaled = false

    init(kind: FieldTestKind) {
        self.kind = kind
        gps.onLocation = { [weak self] in self?.received($0) }
        gps.onGap = { [weak self] in self?.signalChanged() }
    }
    var needsLocationSettings: Bool { gps.needsLocationSettings || !gps.hasPreciseLocation }
    var progress: Double { min(1, kind == .cooper ? elapsed / 720 : gpsMeters / mileMeters) }
    var elapsedLabel: String { Self.clock(elapsed) }
    var timeLabel: String { Self.clock(kind == .cooper ? max(0, 720 - elapsed).rounded(.up) : elapsed) }

    func start() {
        guard phase == .ready || phase == .aborted else { return }
        cleanup()
        generation = UUID()
        elapsed = 0
        gpsMeters = 0
        gpsGapSeconds = 0
        pedometerMeters = 0
        unmeasuredSeconds = 0
        lowerConfidence = false
        finishSignaled = false
        startedAt = nil
        finishedAt = nil
        startUptime = nil
        countdownDeadline = nil
        countdownEndDate = nil
        countdown = 3
        lastLocation = nil
        lastPreciseDate = nil
        gapBeforeNextFix = false
        interruption = nil
        measurementIssue = nil
        finalizingDistance = false
        hasAccurateFix = false
        requestedAt = .now
        acquisitionUptime = ProcessInfo.processInfo.systemUptime
        phase = .locating
        gps.start(recordInBackground: true)
        motion.start()
        guard !needsLocationSettings else {
            abort("Allow precise location in Settings, then try again.")
            return
        }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self else { return }
                guard self.phase == .locating || self.phase == .countdown || self.phase == .running || self.finalizingDistance else { return }
                self.tick()
            }
        }
    }
    func refreshClock() { tick() }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if phase == .locating || phase == .countdown {
            if needsLocationSettings { abort("Allow precise location in Settings, then try again.") }
            else if now - (acquisitionUptime ?? now) > 60 { abort("GPS isn’t ready. Move outdoors and try again.") }
            if let countdownDeadline { countdown = max(0, Int(ceil(countdownDeadline - now))) }
            return
        }
        guard let startUptime else { return }
        if finalizingDistance {
            if now - startUptime > 740, processing == nil { finalizeWithoutFix() }
            return
        }
        guard phase == .running else { return }
        elapsed = max(0, now - startUptime)
        if let lastPreciseDate, Date.now.timeIntervalSince(lastPreciseDate) > 5 {
            hasAccurateFix = false
            lowerConfidence = true
        }
        if kind != .cooper {
            let outage = lastPreciseDate.map { max(0, Date.now.timeIntervalSince($0)) } ?? 0
            // Let a short outage recover, but enforce the cumulative limit throughout.
            let pendingGap = outage > 20 ? outage : 0
            if gpsGapSeconds + pendingGap > elapsed * 0.1 + 0.001 {
                abort("GPS gaps exceeded 10% of the test. No result saved; try again.")
                return
            }
        }
        if kind == .cooper {
            let gapEnd = startedAt.map { min(Date.now, $0.addingTimeInterval(720)) } ?? Date.now
            let pendingGap = lastPreciseDate.map { max(0, gapEnd.timeIntervalSince($0)) } ?? 0
            if gpsGapSeconds + (pendingGap > 5 ? pendingGap : 0) > 72 {
                abort("GPS gaps exceeded 10% of the test. No result saved; try again.")
                return
            }
            if elapsed >= 720 {
                elapsed = 720
                finishedAt = startedAt?.addingTimeInterval(720)
                finalizingDistance = true
                phase = .finished
                signalFinish()
            }
        }
    }
    private func received(_ location: CLLocation) {
        guard phase == .locating || phase == .countdown || phase == .running || finalizingDistance else { return }
        guard !needsLocationSettings else { signalChanged(); return }
        guard location.horizontalAccuracy.isFinite, (0...20).contains(location.horizontalAccuracy),
              (-1...20).contains(Date.now.timeIntervalSince(location.timestamp)) else {
            signalChanged()
            return
        }
        if phase == .locating {
            guard let requestedAt, location.timestamp >= requestedAt else { return }
            countdownDeadline = ProcessInfo.processInfo.systemUptime + 3
            countdownEndDate = Date.now.addingTimeInterval(3)
            phase = .countdown
            return
        }
        if phase == .countdown {
            guard let countdownEndDate, location.timestamp >= countdownEndDate,
                  Date.now.timeIntervalSince(location.timestamp) <= 3 else { return }
            begin(at: location)
            return
        }
        guard location.timestamp > (lastPreciseDate ?? location.timestamp) else { return }
        if let previous = lastLocation {
            let duration = location.timestamp.timeIntervalSince(previous.timestamp)
            guard duration > 0, location.distance(from: previous) / duration < 8,
                  !(location.speedAccuracy >= 0 && location.speed >= 8) else {
                signalChanged()
                return
            }
        }
        lastPreciseDate = location.timestamp
        hasAccurateFix = true
        pending.append((location, gapBeforeNextFix))
        gapBeforeNextFix = false
        processLocations()
    }
    private func begin(at location: CLLocation) {
        startedAt = location.timestamp
        startUptime = ProcessInfo.processInfo.systemUptime - max(0, Date.now.timeIntervalSince(location.timestamp))
        lastPreciseDate = location.timestamp
        lastLocation = location
        hasAccurateFix = true
        phase = .running
    }
    private func processLocations() {
        guard processing == nil else { return }
        let token = generation
        processing = Task { [weak self] in
            guard let self else { return }
            while !self.pending.isEmpty, !Task.isCancelled, self.generation == token {
                let fix = self.pending.removeFirst()
                await self.measure(fix.location, signaledGap: fix.gap, token: token)
            }
            if self.generation == token { self.processing = nil }
        }
    }
    private func measure(_ location: CLLocation, signaledGap: Bool, token: UUID) async {
        guard let previous = lastLocation, let startedAt else { return }
        let fullSeconds = location.timestamp.timeIntervalSince(previous.timestamp)
        guard fullSeconds > 0 else { return }
        let straightMeters = location.distance(from: previous)
        guard straightMeters.isFinite, straightMeters / fullSeconds < 8,
              !(location.speedAccuracy >= 0 && location.speed >= 8) else {
            gapBeforeNextFix = true
            hasAccurateFix = false
            return
        }
        let end = kind == .cooper ? min(location.timestamp, startedAt.addingTimeInterval(720)) : location.timestamp
        let seconds = end.timeIntervalSince(previous.timestamp)
        guard seconds > 0 else { return }
        let isGap = signaledGap || fullSeconds > 5
        var meters = straightMeters * seconds / fullSeconds
        var motionMeters = 0.0
        if isGap {
            let steps = await motion.distance(from: previous.timestamp, to: end)
            guard generation == token, !Task.isCancelled else { return }
            lowerConfidence = true
            gpsGapSeconds += seconds
            if let steps {
                meters = steps
                pedometerMeters += steps
                motionMeters = steps
            } else if fullSeconds > 20 {
                // Never invent distance through a long gap without motion evidence.
                meters = 0
                unmeasuredSeconds += seconds
            }
        }
        let priorMeters = gpsMeters
        gpsMeters += meters
        lastLocation = location
        if kind == .cooper, location.timestamp >= startedAt.addingTimeInterval(720) {
            complete(seconds: 720, meters: gpsMeters)
        } else if kind != .cooper, gpsMeters >= mileMeters, meters > 0 {
            let fraction = (mileMeters - priorMeters) / meters
            if isGap {
                gpsGapSeconds -= seconds * (1 - fraction)
                pedometerMeters -= motionMeters * (1 - fraction)
            }
            let finishSeconds = previous.timestamp.timeIntervalSince(startedAt) + seconds * fraction
            complete(seconds: finishSeconds, meters: mileMeters)
        }
    }
    private func signalChanged() {
        hasAccurateFix = false
        gapBeforeNextFix = true
        if needsLocationSettings || gps.denied {
            abort("Allow precise location in Settings, then try again.")
        } else if gps.failed {
            // Re-establish the existing background location stream; the clock never stops.
            gps.stop()
            gps.start(recordInBackground: true)
        }
    }
    private func finalizeWithoutFix() {
        guard processing == nil, let previous = lastLocation, let startedAt else { return }
        let token = generation
        processing = Task { [weak self] in
            guard let self else { return }
            let end = startedAt.addingTimeInterval(720)
            let seconds = end.timeIntervalSince(previous.timestamp)
            let meters = seconds > 0 && seconds <= 20 ? await self.motion.distance(from: previous.timestamp, to: end) : nil
            guard self.generation == token, !Task.isCancelled else { return }
            self.gpsGapSeconds += max(0, seconds)
            self.lowerConfidence = true
            if let meters {
                self.pedometerMeters += meters
                self.complete(seconds: 720, meters: self.gpsMeters + meters)
            } else {
                self.failMeasurement("The finish distance is incomplete. No result saved; try again.")
            }
        }
    }
    private func complete(seconds: Double, meters: Double) {
        elapsed = seconds
        gpsMeters = meters
        finishedAt = startedAt?.addingTimeInterval(seconds)
        if gpsGapSeconds > seconds * 0.1 + 0.001 {
            abort("GPS gaps exceeded 10% of the test. No result saved; try again.")
            return
        }
        if unmeasuredSeconds > 0 {
            failMeasurement("Distance is missing through a long GPS gap. No result saved; try again.")
            return
        }
        finalizingDistance = false
        phase = .finished
        signalFinish()
        cleanup()
    }
    private func signalFinish() {
        guard !finishSignaled else { return }
        finishSignaled = true
        let audio = AVAudioSession.sharedInstance()
        do {
            try audio.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try audio.setActive(true)
            _ = try finishAlert.play()
            Task {
                try? await Task.sleep(for: .milliseconds(400))
                try? audio.setActive(false, options: .notifyOthersOnDeactivation)
            }
        } catch { NSLog("EleRun test finish tone unavailable.") }
    }
    private func failMeasurement(_ reason: String) {
        measurementIssue = reason
        finalizingDistance = false
        phase = .finished
        cleanup()
    }
    func abort(_ reason: String) {
        guard phase == .locating || phase == .countdown || phase == .running || finalizingDistance else { return }
        interruption = reason
        finalizingDistance = false
        phase = .aborted
        cleanup()
    }
    func cleanup() {
        generation = UUID()
        timer?.cancel()
        timer = nil
        processing?.cancel()
        processing = nil
        pending.removeAll()
        gps.stop()
        motion.stop()
    }
    private static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds).rounded(.down))
        return String(format: "%02d:%02d", whole / 60, whole % 60)
    }
}
