import ActivityKit
import Foundation
import UIKit

@MainActor
final class WorkoutActivityController {
    var message: String?
    private var lastUpdate: Date = .distantPast
    private var previousPhase = ""
    private var previousPaused: Bool?

    func synchronize(_ session: ActiveSession, distance: String, force: Bool = false) async {
        let now = Date.now
        let phase = session.phase(at: now)
        let elapsed = session.elapsed(at: now)
        let title = elapsed >= session.totalSeconds ? "Ready to finish" : phase.0.title
        guard force || title != previousPhase || session.isPaused != previousPaused || now.timeIntervalSince(lastUpdate) >= 15 else { return }
        lastUpdate = now
        previousPhase = title
        previousPaused = session.isPaused
        let state = WorkoutActivityAttributes.ContentState(phase: title, paused: session.isPaused, autoPaused: session.autoPaused == true,
            elapsed: elapsed, clockStart: now.addingTimeInterval(-elapsed), clockEnd: now.addingTimeInterval(max(0, session.totalSeconds - elapsed)),
            distance: distance)
        let stale = session.isPaused ? nil : now.addingTimeInterval(min(45, max(1, phase.0.seconds - phase.1)))
        let content = ActivityContent(state: state, staleDate: stale)
        let activities = Activity<WorkoutActivityAttributes>.activities
        for stale in activities where stale.attributes.sessionID != session.id.uuidString {
            await stale.end(nil, dismissalPolicy: .immediate)
        }
        if let current = activities.first(where: { $0.attributes.sessionID == session.id.uuidString }) {
            await current.update(content)
        } else if UIApplication.shared.applicationState == .active {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                message = "Live Activities are off. Enable them for EleRun in iPhone Settings to use lock-screen controls."
                return
            }
            do {
                _ = try Activity.request(attributes: WorkoutActivityAttributes(sessionID: session.id.uuidString, title: session.kind.rawValue), content: content)
                message = nil
            } catch { message = "Lock-screen activity could not start. You can still pause and resume in EleRun." }
        }
    }

    func end(sessionID: String) async {
        for activity in Activity<WorkoutActivityAttributes>.activities where activity.attributes.sessionID == sessionID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        lastUpdate = .distantPast
        previousPhase = ""
        previousPaused = nil
    }
}
