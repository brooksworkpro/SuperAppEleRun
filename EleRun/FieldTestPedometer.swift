import CoreMotion
import Foundation

/// Test-only distance fallback. Core Motion objects never cross the callback's queue.
@MainActor
final class FieldTestPedometer {
    /// Created when a check starts: creating it can already make iOS ask for Motion access.
    private var pedometer: CMPedometer?
    private var pending: CheckedContinuation<Double?, Never>?
    private var requestID: UUID?
    private var timeout: Task<Void, Never>?

    func start() {
        guard CMPedometer.isDistanceAvailable() else { return }
        // Start in context so Motion permission is requested before a gap needs it.
        let pedometer = pedometer ?? CMPedometer()
        self.pedometer = pedometer
        pedometer.startUpdates(from: .now) { @Sendable _, _ in }
    }

    /// Zero is a valid covered reading; the runtime keeps at least the GPS straight line.
    func distance(from start: Date, to end: Date) async -> Double? {
        guard !Task.isCancelled, CMPedometer.isDistanceAvailable(), let pedometer, end > start else { return nil }
        resolve(nil)
        let token = UUID()
        return await withCheckedContinuation { continuation in
            pending = continuation
            requestID = token
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3), clock: .continuous)
                guard !Task.isCancelled, self?.requestID == token else { return }
                self?.resolve(nil)
            }
            pedometer.queryPedometerData(from: start, to: end) { @Sendable [weak self] data, error in
                let meters = error == nil ? data?.distance?.doubleValue : nil
                let coveredStart = data?.startDate
                let coveredEnd = data?.endDate
                Task { @MainActor [weak self] in
                    guard let self, self.requestID == token else { return }
                    let covered = coveredStart.map { abs($0.timeIntervalSince(start)) <= 1 } == true
                        && coveredEnd.map { abs($0.timeIntervalSince(end)) <= 1 } == true
                    let valid = meters.map { $0.isFinite && $0 >= 0 && $0 / end.timeIntervalSince(start) < 8 } == true
                    self.resolve(covered && valid ? meters : nil)
                }
            }
        }
    }

    func stop() {
        pedometer?.stopUpdates()
        resolve(nil)
    }

    private func resolve(_ value: Double?) {
        timeout?.cancel()
        timeout = nil
        requestID = nil
        let continuation = pending
        pending = nil
        continuation?.resume(returning: value)
    }
}
