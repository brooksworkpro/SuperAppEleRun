import Foundation

extension WatchLink {
    /// A disposable display value. The watch needs no routes, workout IDs or history.
    struct Expedition: Codable, Equatable, Sendable {
        let summit: Int
        let remainingMeters: Double
        /// Nil means saved progress only. A measured flat workout contributes zero.
        let liveGain: Double?
        let imperial: Bool

        enum State { case saved, estimate, pending, complete }
        var state: State {
            if remainingMeters > 0 { return liveGain == nil ? .saved : .estimate }
            return liveGain == nil ? .complete : .pending
        }

        /// Ignore an unknown summit without dropping the rest of the workout status.
        var peak: ExpeditionPeak? {
            guard let peak = ExpeditionPeak(rawValue: summit),
                  remainingMeters.isFinite, (0...peak.meters).contains(remainingMeters),
                  state != .complete || peak == .everest else { return nil }
            if let liveGain {
                guard liveGain.isFinite, liveGain >= 0, state != .pending || liveGain > 0 else { return nil }
            }
            return peak
        }
        var fraction: Double {
            guard let peak else { return 0 }
            return 1 - remainingMeters / peak.meters
        }
        var headline: String {
            switch state {
            case .saved, .estimate: "\(ExpeditionPeak.format(remainingMeters, imperial: imperial)) to go"
            case .pending: "Summit pending"
            case .complete: "All summits reached"
            }
        }
        var detail: String {
            switch state {
            case .saved: "Saved progress only"
            case .estimate: "Est. gain \(ExpeditionPeak.format(liveGain ?? 0, imperial: imperial))"
            case .pending: "Save on iPhone"
            case .complete: "\(ExpeditionPeak.allCases.count) of \(ExpeditionPeak.allCases.count)"
            }
        }
    }
}

extension WatchLink.Status {
    /// After two missed updates return to the controls. Don't show an estimate
    /// from a delayed packet, a past phase, a fitness check or a finished session.
    func visibleExpedition(at now: Date, receivedAt: Date?) -> WatchLink.Expedition? {
        let limit = WatchLink.statusInterval * 2.5
        guard canPause, style != .done, let expedition, expedition.peak != nil,
              let receivedAt, now.timeIntervalSince(receivedAt) <= limit,
              abs(now.timeIntervalSince(sentAt)) <= limit,
              let left = secondsLeft(at: now), left > 0 else { return nil }
        return expedition
    }
}

extension WatchLink.Expedition {
    static func snapshot(total: Double, live: Double?, imperial: Bool) -> Self {
        guard let next = ExpeditionPeak.allCases.first(where: { $0.meters > total }) else {
            return .init(summit: ExpeditionPeak.everest.id, remainingMeters: 0, liveGain: nil, imperial: imperial)
        }
        let estimate = total + (live ?? 0)
        // Hold the highest new flag until the phone confirms the workout.
        let peak = ExpeditionPeak.allCases.last { $0.meters > total && $0.meters <= estimate } ?? next
        return .init(summit: peak.id, remainingMeters: max(0, peak.meters - estimate),
                     liveGain: live, imperial: imperial)
    }
}
