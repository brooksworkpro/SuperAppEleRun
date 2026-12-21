import Foundation

extension ActiveSession {
    /// An explicit pause (including audio loss) takes ownership of an automatic
    /// stop without starting another break or advancing the recorded clock.
    @discardableResult
    mutating func changePause(_ pause: Bool, automatic: Bool, at now: Date) -> Bool {
        if pause == isPaused {
            guard pause, !automatic, autoPaused == true else { return false }
        } else if pause {
            accumulated = elapsed(at: now)
            resumedAt = nil
        } else {
            guard !automatic || autoPaused == true else { return false }
            resumedAt = now
        }
        autoPaused = pause && automatic
        checkpoint = now
        return true
    }

    /// Motion while stopped may wake the timer. Cached locations and pulse
    /// samples from before that resume must never enter the new segment.
    func acceptsLiveSample(at date: Date, now: Date) -> Bool {
        guard let resumedAt, date >= max(startedAt, resumedAt), date <= now else { return false }
        return elapsed(at: date) < totalSeconds
    }
}
