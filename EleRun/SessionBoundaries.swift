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
            capture?.beginPause(at: now)
        } else {
            guard !automatic || autoPaused == true else { return false }
            capture?.endPause(at: now)
            resumedAt = now
        }
        autoPaused = pause && automatic
        checkpoint = now
        return true
    }

    /// Relaunch at the last durable active second. Reopening a paused session
    /// must preserve the original stop, even if a later checkpoint was written.
    mutating func recoverAtCheckpoint() {
        let last = checkpoint ?? startedAt
        accumulated = elapsed(at: last)
        capture?.repairPauses(resumedAt: resumedAt)
        capture?.beginPause(at: last)
        resumedAt = nil
        autoPaused = false
        recovered = true
    }

    /// Motion while stopped may wake the timer. Cached locations and pulse
    /// samples from before that resume must never enter the new segment.
    func acceptsLiveSample(at date: Date, now: Date) -> Bool {
        guard let resumedAt, date >= max(startedAt, resumedAt), date <= now else { return false }
        return elapsed(at: date) < totalSeconds
    }
}

private extension WorkoutCapture {
    mutating func beginPause(at date: Date) {
        guard pauses.isEmpty || pauses.last?.end != nil else { return }
        pauses.append(WorkoutPause(start: date))
    }

    mutating func endPause(at date: Date) {
        guard let index = pauses.indices.last, pauses[index].end == nil,
              date >= pauses[index].start else { return }
        pauses[index].end = date
    }

    mutating func repairPauses(resumedAt: Date?) {
        // Earlier builds opened another stop on every relaunch and closed
        // only the last one. Keep the first start and the eventual resume.
        if pauses.dropLast().contains(where: { $0.end == nil }) {
            var repaired: [WorkoutPause] = []
            for pause in pauses {
                if let index = repaired.indices.last, repaired[index].end == nil,
                   pause.start >= repaired[index].start {
                    repaired[index].end = pause.end
                } else {
                    repaired.append(pause)
                }
            }
            pauses = repaired
        }
        // The old resume checkpoint could precede its recorder update.
        if let resumedAt { endPause(at: resumedAt) }
    }
}
