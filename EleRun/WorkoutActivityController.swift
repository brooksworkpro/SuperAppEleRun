import ActivityKit
import Foundation
import UIKit

@MainActor
final class WorkoutActivityController {
    var message: String?
    private var lastUpdate: Date = .distantPast
    private var previousPhase = ""
    private var previousPaused: Bool?
    private var previousDistanceUnit = ""

    func synchronize(_ session: ActiveSession, distance: String, force: Bool = false) async {
        let now = Date.now
        let phase = session.phase(at: now)
        let elapsed = session.elapsed(at: now)
        let title = elapsed >= session.totalSeconds ? "Ready to finish" : phase.0.title
        let distanceUnit = distance.split(separator: " ").last.map(String.init) ?? ""
        guard force || title != previousPhase || session.isPaused != previousPaused
            || distanceUnit != previousDistanceUnit || now.timeIntervalSince(lastUpdate) >= 15 else { return }
        lastUpdate = now
        previousPhase = title
        previousPaused = session.isPaused
        previousDistanceUnit = distanceUnit
        let state = WorkoutActivityAttributes.ContentState(phase: title, paused: session.isPaused, autoPaused: session.autoPaused == true,
            elapsed: elapsed, clockStart: now.addingTimeInterval(-elapsed), clockEnd: now.addingTimeInterval(max(0, session.totalSeconds - elapsed)),
            distance: distance)
        let stale = session.isPaused ? nil : now.addingTimeInterval(min(45, max(1, phase.0.seconds - phase.1)))
        let attributes = WorkoutActivityAttributes(sessionID: session.id.uuidString, title: session.kind.rawValue)
        let canRequest = UIApplication.shared.applicationState == .active
        message = await Self.updateActivity(attributes: attributes, state: state, staleDate: stale, canRequest: canRequest)
    }

    // ActivityKit handles stay inside this nonisolated async scope. Only value
    // snapshots cross from the main-actor workout UI into the system service.
    private nonisolated static func updateActivity(attributes: WorkoutActivityAttributes,
        state: WorkoutActivityAttributes.ContentState, staleDate: Date?, canRequest: Bool) async -> String? {
        let content = ActivityContent(state: state, staleDate: staleDate)
        for activity in Activity<WorkoutActivityAttributes>.activities where activity.attributes.sessionID != attributes.sessionID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        if let current = Activity<WorkoutActivityAttributes>.activities.first(where: { $0.attributes.sessionID == attributes.sessionID }) {
            await current.update(content)
        } else if canRequest {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                return "Live Activities are off. Enable them for EleRun in iPhone Settings to use lock-screen controls."
            }
            do {
                _ = try Activity.request(attributes: attributes, content: content)
            } catch {
                return "Lock-screen activity could not start. You can still pause and resume in EleRun."
            }
        }
        return nil
    }

    func end(sessionID: String) async {
        await Self.endActivity(sessionID: sessionID)
        lastUpdate = .distantPast
        previousPhase = ""
        previousPaused = nil
        previousDistanceUnit = ""
    }

    private nonisolated static func endActivity(sessionID: String) async {
        for activity in Activity<WorkoutActivityAttributes>.activities where activity.attributes.sessionID == sessionID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
