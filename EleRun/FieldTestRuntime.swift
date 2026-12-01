import CoreLocation
import Foundation
import Observation

/// A foreground-only, continuous stopwatch. No workout auto-pause or training rewards.
@MainActor @Observable
final class FieldTestRuntime {
    enum Phase: Equatable { case ready, running, finished, aborted }
    var phase: Phase = .ready
    var elapsed: Double = 0
    var finishedAt: Date?
    var startedAt: Date?
    var gpsMeters: Double = 0
    var interruption: String?
    var usesGPS = false
    let kind: FieldTestKind
    let gps = WorkoutGPS()
    private var startUptime: TimeInterval?
    private var timer: Task<Void, Never>?
    private var recorder: RouteRecorder?

    init(kind: FieldTestKind) {
        self.kind = kind
        gps.onLocation = { [weak self] in self?.received($0) }
        gps.onGap = { [weak self] in self?.recorder?.gap() }
    }
    func prepareGPS(_ enabled: Bool) {
        usesGPS = enabled
        if enabled { gps.start() } else { gps.stop() }
    }
    func start() {
        guard phase == .ready else { return }
        elapsed = 0
        startedAt = .now
        startUptime = ProcessInfo.processInfo.systemUptime
        recorder = usesGPS ? RouteRecorder(capture: WorkoutCapture(mode: .outdoor, startedAt: .now)) : nil
        phase = .running
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self, self.phase == .running else { return }
                self.tick()
            }
        }
    }
    private func tick() {
        guard let startUptime, phase == .running else { return }
        elapsed = max(0, ProcessInfo.processInfo.systemUptime - startUptime)
        if kind == .cooper, elapsed >= 720 { complete(seconds: 720) }
    }
    func finishMile() {
        guard kind != .cooper, phase == .running, let startUptime else { return }
        complete(seconds: max(0, ProcessInfo.processInfo.systemUptime - startUptime))
    }
    private func complete(seconds: Double) {
        elapsed = seconds
        // Preserve the true timed-test deadline, even if the UI update arrives slightly late.
        finishedAt = startedAt?.addingTimeInterval(seconds) ?? .now
        phase = .finished
        cleanup()
    }
    func abort(_ reason: String) {
        guard phase == .running else { return }
        if let startUptime { elapsed = max(0, ProcessInfo.processInfo.systemUptime - startUptime) }
        interruption = reason
        phase = .aborted
        cleanup()
    }
    private func received(_ location: CLLocation) {
        guard phase == .running, let startedAt,
              location.timestamp >= startedAt else { return }
        tick()
        guard phase == .running else { return }
        recorder?.accept(location, elapsed: location.timestamp.timeIntervalSince(startedAt), phase: kind.title)
        gpsMeters = recorder?.capture.distanceMeters ?? 0
    }
    func cleanup() {
        timer?.cancel()
        timer = nil
        gps.stop()
        recorder = nil
    }
    var timeLabel: String {
        let seconds = Int(kind == .cooper ? max(0, 720 - elapsed).rounded(.up) : elapsed.rounded(.down))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
