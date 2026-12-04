import CoreLocation
import Foundation
import Observation

/// Foreground-only GPS field tests. No pauses, workout exports, or training rewards.
@MainActor @Observable
final class FieldTestRuntime {
    enum Phase: Equatable { case ready, locating, running, finished, aborted }
    private(set) var phase: Phase = .ready
    private(set) var elapsed: Double = 0
    private(set) var finishedAt: Date?
    private(set) var startedAt: Date?
    private(set) var gpsMeters: Double = 0
    private(set) var interruption: String?
    private(set) var finalizingDistance = false
    private(set) var measurementIssue: String?
    private(set) var hasAccurateFix = false
    let kind: FieldTestKind
    let gps = WorkoutGPS()
    private let mileMeters = 1609.344
    private var requestedAt: Date?
    private var acquisitionUptime: TimeInterval?
    private var startUptime: TimeInterval?
    private var lastFixUptime: TimeInterval?
    private var lastLocationDate: Date?
    private var timer: Task<Void, Never>?
    private var recorder: RouteRecorder?

    init(kind: FieldTestKind) {
        self.kind = kind
        gps.onLocation = { [weak self] in self?.received($0) }
        gps.onGap = { [weak self] in self?.signalChanged() }
    }

    var needsLocationSettings: Bool { gps.needsLocationSettings || !gps.hasPreciseLocation }
    var progress: Double { min(1, kind == .cooper ? elapsed / 720 : gpsMeters / mileMeters) }
    var elapsedLabel: String { Self.clock(elapsed) }
    var timeLabel: String {
        Self.clock(kind == .cooper ? max(0, 720 - elapsed).rounded(.up) : elapsed)
    }

    func start() {
        guard phase == .ready || phase == .aborted else { return }
        cleanup()
        elapsed = 0
        gpsMeters = 0
        startedAt = nil
        finishedAt = nil
        startUptime = nil
        lastFixUptime = nil
        lastLocationDate = nil
        interruption = nil
        measurementIssue = nil
        finalizingDistance = false
        hasAccurateFix = false
        requestedAt = .now
        acquisitionUptime = ProcessInfo.processInfo.systemUptime
        phase = .locating
        gps.start(recordInBackground: false)
        guard !needsLocationSettings else {
            abort("Allow precise location in Settings, then try again.")
            return
        }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self else { return }
                guard self.phase == .locating || self.phase == .running || self.finalizingDistance else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if phase == .locating {
            if gps.denied || needsLocationSettings { abort("Allow precise location in Settings, then try again.") }
            else if now - (acquisitionUptime ?? now) > 60 { abort("GPS isn’t ready. Move outdoors and try again.") }
            return
        }
        guard let startUptime else { return }
        if finalizingDistance {
            if now - startUptime > 725 { failEndpoint() }
            return
        }
        guard phase == .running else { return }
        elapsed = max(0, now - startUptime)
        if kind == .cooper, elapsed >= 720 {
            // Show the finish/heart-rate screen at the deadline. A bracketing GPS fix
            // may arrive shortly afterward; only its interpolated distance at 12:00 counts.
            elapsed = 720
            finishedAt = startedAt?.addingTimeInterval(720)
            finalizingDistance = true
            phase = .finished
        } else if now - (lastFixUptime ?? now) > 10 {
            abort("GPS signal was lost. No result saved; try again.")
        }
    }

    private func begin(at location: CLLocation) {
        let delay = max(0, Date.now.timeIntervalSince(location.timestamp))
        startedAt = location.timestamp
        startUptime = ProcessInfo.processInfo.systemUptime - delay
        lastFixUptime = startUptime
        lastLocationDate = location.timestamp
        recorder = RouteRecorder(capture: WorkoutCapture(mode: .outdoor, startedAt: location.timestamp))
        recorder?.accept(location, elapsed: 0, phase: kind.title)
        hasAccurateFix = true
        phase = .running
    }

    private func received(_ location: CLLocation) {
        guard phase == .locating || phase == .running || finalizingDistance else { return }
        guard !needsLocationSettings else { signalChanged(); return }
        guard location.horizontalAccuracy.isFinite, (0...20).contains(location.horizontalAccuracy),
              (-1...3).contains(Date.now.timeIntervalSince(location.timestamp)) else {
            hasAccurateFix = false
            return
        }
        if phase == .locating {
            guard let requestedAt, location.timestamp >= requestedAt else { return }
            begin(at: location)
            return
        }
        guard let startedAt, let anchor = recorder?.anchor,
              location.timestamp > (lastLocationDate ?? startedAt) else { return }
        let seconds = location.timestamp.timeIntervalSince(startedAt)
        let priorSeconds = anchor.timestamp.timeIntervalSince(startedAt)
        let priorDistance = recorder?.capture.distanceMeters ?? 0
        lastLocationDate = location.timestamp
        recorder?.accept(location, elapsed: seconds, phase: kind.title)
        guard let capture = recorder?.capture, capture.gaps == 0 else {
            abort("GPS signal was interrupted. No result saved; try again.")
            return
        }
        hasAccurateFix = true
        lastFixUptime = ProcessInfo.processInfo.systemUptime - max(0, Date.now.timeIntervalSince(location.timestamp))
        if kind == .cooper, seconds >= 720 {
            guard priorSeconds <= 720, seconds - priorSeconds <= 5, seconds <= 725 else {
                failEndpoint()
                return
            }
            let fraction = (720 - priorSeconds) / (seconds - priorSeconds)
            let meters = priorDistance + (capture.distanceMeters - priorDistance) * fraction
            complete(seconds: 720, meters: meters)
        } else if kind != .cooper, capture.distanceMeters >= mileMeters {
            let fraction = (mileMeters - priorDistance) / (capture.distanceMeters - priorDistance)
            let finishSeconds = priorSeconds + (seconds - priorSeconds) * fraction
            complete(seconds: finishSeconds, meters: mileMeters)
        } else if phase == .running {
            gpsMeters = capture.distanceMeters
        }
    }

    private func signalChanged() {
        hasAccurateFix = false
        if needsLocationSettings || gps.denied {
            abort("Allow precise location in Settings, then try again.")
        } else if gps.failed {
            abort("GPS was interrupted. No result saved; try again.")
        }
        // Brief weak fixes do not invent distance or stop the clock. Timestamp and
        // route-quality limits above reject a substantial gap before a result can save.
    }

    private func complete(seconds: Double, meters: Double) {
        elapsed = seconds
        gpsMeters = meters
        finishedAt = startedAt?.addingTimeInterval(seconds)
        finalizingDistance = false
        phase = .finished
        cleanup()
    }

    private func failEndpoint() {
        elapsed = 720
        finishedAt = startedAt?.addingTimeInterval(720)
        measurementIssue = "GPS was lost at the finish. No result saved; try again."
        finalizingDistance = false
        phase = .finished
        cleanup()
    }

    func abort(_ reason: String) {
        if phase == .finished, finalizingDistance {
            measurementIssue = reason
            finalizingDistance = false
            cleanup()
            return
        }
        guard phase == .locating || phase == .running else { return }
        interruption = reason
        phase = .aborted
        cleanup()
    }

    func cleanup() {
        timer?.cancel()
        timer = nil
        gps.stop()
        recorder = nil
    }

    private static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds).rounded(.down))
        return String(format: "%02d:%02d", whole / 60, whole % 60)
    }
}
