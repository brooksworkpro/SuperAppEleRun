import AVFoundation
import CoreLocation
import Foundation
import HealthKit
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
    /// iOS 26+: live heart rate readings from the workout session, start to 15 s past the finish.
    private(set) var liveReadings: [HeartReading] = []
    /// Readings from the Apple Watch, over the same span.
    private(set) var watchReadings: [HeartReading] = []
    /// The live reading closest to the finish, within 15 seconds, from the best live source.
    var finishReading: LiveHeartRate.FinishReading? {
        finishedAt.flatMap { LiveHeartRate.finishReading(watch: watchReadings, sensor: liveReadings, finish: $0) }
    }
    let kind: FieldTestKind
    let gps = WorkoutGPS()
    private let motion = FieldTestPedometer()
    private let finishAlert = WorkoutAlerts()
    private let mileMeters = 1609.344
    private let testClock = ContinuousClock()
    private var acquisitionInstant: ContinuousClock.Instant?
    private var countdownDeadline: ContinuousClock.Instant?
    private var countdownEndDate: Date?
    private var startInstant: ContinuousClock.Instant?
    private var lastPreciseDate: Date?
    private var lastLocation: CLLocation?
    private var checkedGapThrough: Date?
    private var requestedAt: Date?
    private var timer: Task<Void, Never>?
    private var processing: Task<Void, Never>?
    private var pending: [CLLocation] = []
    private var unmeasuredSeconds: Double = 0
    private var generation = UUID()
    private var finishSignaled = false
    private var live: Any?
    private var liveHealth: HKHealthStore?
    private var liveHeartRate = false
    private var liveEnd: Task<Void, Never>?
    private var watchToken: UUID?

    init(kind: FieldTestKind) {
        self.kind = kind
        gps.onLocation = { [weak self] in self?.received($0) }
        gps.onGap = { [weak self] in self?.signalChanged() }
    }
    var needsLocationSettings: Bool { gps.needsLocationSettings || !gps.hasPreciseLocation }
    var progress: Double { min(1, kind == .cooper ? elapsed / 720 : gpsMeters / mileMeters) }
    var elapsedLabel: String { Self.clock(elapsed) }
    var timeLabel: String { Self.clock(kind == .cooper ? max(0, 720 - elapsed).rounded(.up) : elapsed) }

    /// `health` and `heartRate` start the iOS 26+ workout session for live heart rate.
    func start(health: HKHealthStore? = nil, heartRate: Bool = false) {
        guard phase == .ready || phase == .aborted else { return }
        cleanup()
        liveReadings = []
        watchReadings = []
        liveHealth = health
        liveHeartRate = heartRate
        if #available(iOS 26, *), let health {
            // Prepared while GPS is found, so a sensor can connect before the start.
            let session = BackgroundWorkoutSession()
            session.onHeartRate = { [weak self] in self?.receiveLiveHeartRate($0) }
            if session.prepare(health: health, setup: liveSetup) { live = session }
        }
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
        startInstant = nil
        countdownDeadline = nil
        countdownEndDate = nil
        countdown = 3
        lastLocation = nil
        lastPreciseDate = nil
        checkedGapThrough = nil
        interruption = nil
        measurementIssue = nil
        finalizingDistance = false
        hasAccurateFix = false
        requestedAt = .now
        acquisitionInstant = testClock.now
        phase = .locating
        gps.start(recordInBackground: true)
        motion.start()
        guard !needsLocationSettings else {
            abort("Allow precise location in Settings, then try again.")
            return
        }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200), clock: .continuous)
                guard !Task.isCancelled, let self else { return }
                guard self.phase == .locating || self.phase == .countdown || self.phase == .running || self.finalizingDistance else { return }
                self.tick()
            }
        }
    }
    func refreshClock() { tick() }

    private func tick() {
        let now = testClock.now
        if phase == .locating || phase == .countdown {
            if needsLocationSettings { abort("Allow precise location in Settings, then try again.") }
            else if (acquisitionInstant ?? now).duration(to: now) > .seconds(60) {
                abort("GPS isn’t ready. Move outdoors and try again.")
            }
            if let countdownDeadline { countdown = max(0, Int(ceil(Self.seconds(now.duration(to: countdownDeadline))))) }
            return
        }
        guard let startInstant else { return }
        let clockSeconds = Self.seconds(startInstant.duration(to: now))
        if finalizingDistance {
            if clockSeconds > 740, processing == nil { finalizeWithoutFix() }
            return
        }
        guard phase == .running else { return }
        elapsed = max(0, clockSeconds)
        let gapEnd = kind == .cooper ? startedAt.map { min(Date.now, $0.addingTimeInterval(720)) } ?? Date.now : Date.now
        let outage = lastPreciseDate.map { max(0, gapEnd.timeIntervalSince($0)) } ?? 0
        if outage > 5 { hasAccurateFix = false }
        let pendingGap = outage > 5 ? outage : 0
        let recordingGapLimit = kind == .cooper ? 72 : max(elapsed * 0.1, 48)
        if gpsGapSeconds + pendingGap > recordingGapLimit {
            abort("GPS gaps lasted too long. No result saved; try again.")
            return
        }
        if outage > 20 { checkLongGap(until: gapEnd) }
        if kind == .cooper, elapsed >= 720 {
            elapsed = 720
            finishedAt = startedAt?.addingTimeInterval(720)
            finalizingDistance = true
            phase = .finished
            signalFinish()
        }
        updateWatch()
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
            countdownDeadline = testClock.now.advanced(by: .seconds(3))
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
        pending.append(location)
        processLocations()
    }
    @available(iOS 26, *)
    private var liveSetup: BackgroundWorkoutSession.Setup {
        .init(mode: .outdoor, walking: kind == .rockport, heartRate: liveHeartRate)
    }

    private func receiveLiveHeartRate(_ reading: HeartReading) {
        guard accepts(reading), !LiveHeartRate.contains(liveReadings, reading) else { return }
        liveReadings.append(reading)
    }

    private func receiveWatchHeartRate(_ reading: HeartReading) {
        guard accepts(reading), !LiveHeartRate.contains(watchReadings, reading) else { return }
        watchReadings.append(reading)
    }

    /// Real readings from the start to 15 seconds past the finish.
    private func accepts(_ reading: HeartReading) -> Bool {
        guard let startedAt else { return false }
        return reading.date >= startedAt && reading.bpm.isFinite && (30...240).contains(reading.bpm)
            && reading.date <= (finishedAt ?? .distantFuture).addingTimeInterval(LiveHeartRate.finishWindow)
    }

    private func begin(at location: CLLocation) {
        // Heart rate source order: the Apple Watch, then the iOS 26+ session's sensor. While the
        // watch runs, the iPhone's own session waits, prepared.
        if liveHeartRate {
            watchToken = WatchWorkoutLink.shared.begin(walking: kind == .rockport, outdoor: true, handlers: watchHandlers())
        }
        if watchToken == nil { startPhoneSession(at: location.timestamp) }
        startedAt = location.timestamp
        let fixAge = max(0, Date.now.timeIntervalSince(location.timestamp))
        startInstant = testClock.now.advanced(by: .seconds(-fixAge))
        lastPreciseDate = location.timestamp
        lastLocation = location
        hasAccurateFix = true
        phase = .running
        updateWatch()
    }
    private func processLocations() {
        guard processing == nil, !pending.isEmpty else { return }
        let token = generation
        processing = Task { [weak self] in
            guard let self else { return }
            while !self.pending.isEmpty, !Task.isCancelled, self.generation == token {
                let fix = self.pending.removeFirst()
                await self.measure(fix, token: token)
            }
            if self.generation == token { self.processing = nil }
        }
    }
    private func measure(_ location: CLLocation, token: UUID) async {
        guard let previous = lastLocation, let startedAt else { return }
        let fullSeconds = location.timestamp.timeIntervalSince(previous.timestamp)
        guard fullSeconds > 0 else { return }
        let straightMeters = location.distance(from: previous)
        guard straightMeters.isFinite, straightMeters / fullSeconds < 8,
              !(location.speedAccuracy >= 0 && location.speed >= 8) else {
            hasAccurateFix = false
            return
        }
        let end = kind == .cooper ? min(location.timestamp, startedAt.addingTimeInterval(720)) : location.timestamp
        let seconds = end.timeIntervalSince(previous.timestamp)
        guard seconds > 0 else { return }
        let isGap = fullSeconds > 5
        var meters = straightMeters * seconds / fullSeconds
        var motionMeters = 0.0
        if isGap {
            let steps = await motion.distance(from: previous.timestamp, to: end)
            guard generation == token, !Task.isCancelled else { return }
            lowerConfidence = true
            gpsGapSeconds += seconds
            if let steps {
                meters = max(meters, steps)
                pedometerMeters += steps
                motionMeters = steps
            } else if fullSeconds > 20 {
                unmeasuredSeconds += seconds
                abortLongGap()
                return
            }
        }
        let priorMeters = gpsMeters
        gpsMeters += meters
        lastLocation = location
        checkedGapThrough = nil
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
    private func checkLongGap(until end: Date) {
        guard processing == nil, pending.isEmpty, let previous = lastLocation,
              end.timeIntervalSince(previous.timestamp) > 20 else { return }
        if let checkedGapThrough, end.timeIntervalSince(checkedGapThrough) < 5 { return }
        let token = generation
        // Share the serial motion-query slot with recovered fixes; do not add distance twice.
        processing = Task { [weak self] in
            guard let self else { return }
            let meters = await self.motion.distance(from: previous.timestamp, to: end)
            guard self.generation == token, !Task.isCancelled else { return }
            guard meters != nil else { self.abortLongGap(); return }
            self.checkedGapThrough = end
            self.processing = nil
            self.processLocations()
        }
    }
    private func abortLongGap() {
        abort("GPS was missing for over 20 seconds and motion distance is unavailable. No result saved; try again.")
    }
    private func signalChanged() {
        hasAccurateFix = false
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
            let meters = seconds > 0 ? await self.motion.distance(from: previous.timestamp, to: end) : nil
            guard self.generation == token, !Task.isCancelled else { return }
            if !self.pending.isEmpty {
                self.processing = nil
                self.processLocations()
                return
            }
            self.gpsGapSeconds += max(0, seconds)
            self.lowerConfidence = true
            if let meters {
                self.pedometerMeters += meters
                self.complete(seconds: 720, meters: self.gpsMeters + meters)
            } else if seconds > 20 {
                self.unmeasuredSeconds += seconds
                self.abortLongGap()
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
        updateWatch()
        // Readings just after the finish can be the closest one.
        cleanup(heartRateFor: LiveHeartRate.finishWindow)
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
    func cleanup() { cleanup(heartRateFor: 0) }

    private func cleanup(heartRateFor seconds: Double) {
        endLive(after: seconds)
        generation = UUID()
        timer?.cancel()
        timer = nil
        processing?.cancel()
        processing = nil
        pending.removeAll()
        gps.stop()
        motion.stop()
    }
    private func endLive(after seconds: Double) {
        liveEnd?.cancel()
        liveEnd = nil
        guard live != nil || watchToken != nil else { return }
        guard seconds > 0 else { stopLive(); return }
        liveEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.stopLive()
        }
    }

    private func stopLive() {
        endPhoneSession()
        if let watchToken { WatchWorkoutLink.shared.end(watchToken) }
        watchToken = nil
    }

    private func startPhoneSession(at date: Date) {
        guard #available(iOS 26, *), let liveHealth else { return }
        let session = (live as? BackgroundWorkoutSession) ?? BackgroundWorkoutSession()
        session.onHeartRate = { [weak self] in self?.receiveLiveHeartRate($0) }
        session.start(health: liveHealth, setup: liveSetup, at: date)
        live = session
    }

    private func endPhoneSession() {
        if #available(iOS 26, *), let session = live as? BackgroundWorkoutSession { session.end() }
        live = nil
    }

    private func watchHandlers() -> WatchWorkoutLink.Handlers {
        .init(
            reading: { [weak self] in self?.receiveWatchHeartRate($0) },
            useWatch: { [weak self] in self?.endPhoneSession() },
            useIPhoneSources: { [weak self] in
                guard let self, phase == .running else { return }
                startPhoneSession(at: .now)
            },
            // Checks have no pause.
            setPaused: { _ in })
    }

    /// What the watch shows: the check, its time left (12-minute run) or time, and Done.
    private func updateWatch() {
        guard let watchToken else { return }
        let done = phase == .finished
        let status = WatchLink.Status(
            phase: done ? "Done" : kind == .rockport ? "Walk" : kind == .byuJog ? "Jog" : "Run",
            style: done ? .done : kind == .rockport ? .walk : .jog, phaseNumber: done ? 1 : 0,
            phaseSecondsLeft: kind == .cooper && !done ? max(0, 720 - elapsed) : nil,
            elapsed: elapsed, paused: false, canPause: false, target: nil,
            haptics: EleRunStore.shared.preferences.hapticsEnabled ?? true, sentAt: .now)
        WatchWorkoutLink.shared.update(status, token: watchToken)
    }

    private static func seconds(_ duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
    private static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds).rounded(.down))
        return String(format: "%02d:%02d", whole / 60, whole % 60)
    }
}
