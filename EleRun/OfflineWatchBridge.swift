import Foundation
import SwiftUI
import WatchConnectivity

struct SendWorkoutToWatch: View {
    @Environment(EleRunStore.self) private var store
    let plan: TrainingPlan
    @State private var sending = false
    private let link = WatchWorkoutLink.shared

    var body: some View {
        if link.watchAppInstalled, !store.state.isDemo, store.preferences.healthRequested != false {
            VStack(alignment: .leading, spacing: Space.x8) {
                Button {
                    sending = true
                    Task {
                        await link.prepareOffline(plan, store: store)
                        sending = false
                    }
                } label: {
                    Label(sending ? "Preparing workout…" : "Send to Apple Watch", systemImage: "applewatch")
                }.buttonStyle(SecondaryButtonStyle()).disabled(sending)
                Text(link.transferNote ?? "Take this plan and your coach offline for one workout in the next 24 hours. Wait for Start on Watch before leaving your phone. Saving on Watch syncs the workout to EleRun.")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
        }
    }
}

extension WatchWorkoutLink {
    private static let ownerKey = "EleRun.Watch.owner"
    private static let cancelledKey = "EleRun.Watch.cancelledThrough"
    private static let sentKey = "EleRun.Watch.sent"
    private static let acceptedKey = "EleRun.Watch.accepted"

    private static func steps(_ plan: TrainingPlan) -> [OfflinePlan.Step] {
        plan.phases.map { phase in
            let style: WatchLink.Style = switch phase.resolvedKind {
            case .walk: .walk
            case .jog: .jog
            case .coolDown: .coolDown
            case .warmUp: .warmUp
            }
            return .init(title: phase.title, seconds: phase.seconds, style: phase.isHard ? .hard : style)
        }
    }

    func prepareOffline(_ plan: TrainingPlan, store: EleRunStore) async {
        let session = WCSession.default
        guard session.activationState == .activated, watchAppInstalled, !store.safetyHold,
              !store.state.isDemo, store.state.activeSession == nil, !store.needsProfileSetup,
              store.preferences.healthRequested != false, plan.adjustment != .symptoms,
              !plan.isInterval || store.preferences.intervalScreening?.concern == false else {
            transferNote = "Check your profile, workout readiness and Watch settings on iPhone first."
            return
        }
        let options = store.workoutOptions
        let version = store.planVersion
        let defaults = UserDefaults.standard
        let scope = defaults.string(forKey: Self.ownerKey).flatMap(UUID.init(uuidString:)) ?? UUID()
        let id = UUID()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("EleRun-plan-\(id).json")
        do {
            let opening = CoachMemory(plan: plan, history: store.state.workouts, before: .now,
                                      isDemo: store.state.isDemo)
                .opening(options: options, first: plan.phases.first, remaining: plan.phases.first?.seconds ?? 0)
            var plan = OfflinePlan(id: id, owner: scope, created: .now, title: plan.title,
                steps: Self.steps(plan), original: try JSONEncoder().encode(plan),
                outdoor: options.mode == .outdoor, walking: plan.workoutKind == .walk,
                autoPause: options.autoPause, haptics: store.preferences.hapticsEnabled ?? true,
                imperial: store.preferences.units == .imperial, priorGain: store.expeditions.total,
                volume: options.voiceVolume, clips: [:])
            if options.voice {
                let voice = options.selectedCoach
                let cues: [String: CoachCue] = ["warmUp": .warmup, "walk": .walk, "jog": .jog,
                                                "coolDown": .cooldown, "done": .done, "easy": .startEasy]
                var files = cues.compactMapValues { cue in
                    CoachRecordingLibrary.recordingNames(for: cue, coach: voice).first.flatMap {
                        CoachRecordingLibrary.recordingURL(named: $0, coach: voice)
                    }
                }
                if let opening, let file = CoachRecordingLibrary.recordingURL(named: opening, coach: voice) {
                    files["opening"] = file
                }
                let selectedFiles = files
                plan.clips = try await Task.detached {
                    try selectedFiles.mapValues { try Data(contentsOf: $0) }
                }.value
                guard cues.keys.allSatisfy({ plan.clips[$0] != nil }) else { throw CocoaError(.fileReadCorruptFile) }
            }
            guard plan.isUsable(at: .now) else { throw CocoaError(.fileReadCorruptFile) }
            let payload = plan
            try await Task.detached {
                try JSONEncoder().encode(payload).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
            }.value
            guard version == store.planVersion, !store.safetyHold, store.state.activeSession == nil,
                  session.activationState == .activated else {
                try? FileManager.default.removeItem(at: url)
                transferNote = "Your plan changed. Send the current workout again."
                return
            }
            defaults.set(scope.uuidString, forKey: Self.ownerKey)
            defaults.set(id.uuidString, forKey: Self.sentKey)
            guard applyWatchPolicy(store) else {
                revokeOffline()
                try? FileManager.default.removeItem(at: url)
                transferNote = "Couldn’t send the plan. Check your Watch connection and try again."
                return
            }
            for item in session.outstandingFileTransfers where item.file.metadata?["kind"] as? String == "plan" {
                item.cancel()
            }
            session.transferFile(url, metadata: ["kind": "plan", "id": id.uuidString])
            transferNote = "Queued for Apple Watch. Wait for Start on Watch before leaving your phone."
        } catch {
            try? FileManager.default.removeItem(at: url)
            transferNote = "Couldn’t prepare the Watch workout. Keep your Watch nearby and try again."
        }
    }

    func revokeOffline(erase: Bool = false) {
        let defaults = UserDefaults.standard
        if erase {
            defaults.removeObject(forKey: Self.ownerKey)
            defaults.removeObject(forKey: Self.acceptedKey)
        }
        if erase || defaults.string(forKey: Self.sentKey) != nil {
            defaults.set(Date.now, forKey: Self.cancelledKey)
        }
        defaults.removeObject(forKey: Self.sentKey)
        transferNote = nil
        if erase, WCSession.isSupported(), WCSession.default.activationState == .activated {
            var context: [String: Any] = ["offlinePlan": "", "erase": true,
                "cancelledThrough": defaults.object(forKey: Self.cancelledKey) as? Date ?? .now]
            context[WatchLink.subscribedUntil] = SubscriptionStore.shared.record?.watchAccessEnds
            try? WCSession.default.updateApplicationContext(context)
        }
    }

    /// iOS only sends news that changed, and a reinstalled watch app starts with none. iOS deletes
    /// this folder together with the watch app, so the mark changes and everything is sent again.
    static func installMark(in folder: URL?) -> String? {
        guard let folder else { return nil }
        let file = folder.appending(path: "install")
        if let mark = try? String(contentsOf: file, encoding: .utf8) { return mark }
        let mark = UUID().uuidString
        try? mark.write(to: file, atomically: true, encoding: .utf8)
        return mark
    }

    @discardableResult
    func applyWatchPolicy(_ store: EleRunStore) -> Bool {
        // Saved data that couldn’t be read may hold the workout, so don’t call the iPhone idle then.
        noteIdle(store.canSaveJournal && store.state.activeSession == nil)
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, watchAppInstalled else { return false }
        let defaults = UserDefaults.standard
        let blocked = store.safetyHold || store.state.activeSession != nil
        if blocked || store.needsProfileSetup || store.preferences.healthRequested == false { revokeOffline() }
        if store.state.isDemo, WCSession.default.applicationContext["erase"] as? Bool == true { return false }
        var context: [String: Any] = [
            "offlinePlan": defaults.string(forKey: Self.sentKey) ?? "",
            "blocked": blocked, "haptics": store.preferences.hapticsEnabled ?? true
        ]
        context["cancelledThrough"] = defaults.object(forKey: Self.cancelledKey) as? Date
        context[WatchLink.subscribedUntil] = SubscriptionStore.shared.record?.watchAccessEnds
        context["install"] = Self.installMark(in: WCSession.default.watchDirectoryURL)
        if !store.needsProfileSetup, !store.state.isDemo, store.preferences.healthRequested != false {
            let owner = defaults.string(forKey: Self.ownerKey) ?? UUID().uuidString
            defaults.set(owner, forKey: Self.ownerKey)
            context["owner"] = owner
        }
        if !(WCSession.default.applicationContext as NSDictionary).isEqual(to: context) {
            do { try WCSession.default.updateApplicationContext(context) }
            catch { transferNote = "Watch sync is unavailable. Please retry."; return false }
        }
        return true
    }

    private func imported(_ run: OfflineRecording) async {
        let defaults = UserDefaults.standard
        let store = EleRunStore.shared
        let key = run.plan.id.uuidString
        let existing = store.state.workouts.first { $0.id == run.plan.id }
        var accepted = defaults.stringArray(forKey: Self.acceptedKey) ?? []
        let action = run.plan.importAction(
            pairedOwner: defaults.string(forKey: Self.ownerKey).flatMap(UUID.init(uuidString:)),
            accepted: accepted.contains(key), existing: existing != nil,
            sameStart: existing?.capture?.startedAt == run.clock.started)
        guard action != .reject, let owner = run.plan.owner, !store.needsProfileSetup,
              store.preferences.healthRequested != false, store.canSaveJournal, run.valid(at: .now) else { return }
        var feedback: TrainingFeedback?
        if !run.plan.quickStart {
            guard let original = try? JSONDecoder().decode(TrainingPlan.self, from: run.plan.original),
                  Self.steps(original) == run.plan.steps, original.title == run.plan.title else { return }
            feedback = TrainingFeedback(stage: original.stage, plannedSeconds: original.totalSeconds,
                                        feeling: run.feeling, plan: original)
        }
        if action != .acknowledge {
            if action == .save {
                let capture = WorkoutCapture(mode: run.plan.outdoor ? .outdoor : .indoor,
                    startedAt: run.clock.started, finishedAt: run.through, recordedSeconds: run.elapsed,
                    points: run.points, distanceMeters: run.distance, ascentMeters: run.elevation.ascentMeters,
                    elevationTotals: run.plan.outdoor ? run.elevation : nil, splits: run.splits, gaps: run.gaps,
                    heartRate: run.readings.map { HeartReading(date: $0.date, bpm: $0.bpm) },
                    heartRateSource: run.readings.isEmpty ? nil : "Apple Watch",
                    liveHeartRate: !run.readings.isEmpty, pauses: run.clock.breaks.map { WorkoutPause(start: $0.start, end: $0.end) })
                let record = WorkoutRecord(id: run.plan.id, date: run.clock.started, title: run.plan.title,
                    seconds: run.elapsed, distanceKM: capture.recordedDistanceKM, effort: .moderate,
                    capture: capture, training: feedback,
                    endedAt: run.through)
                guard store.saveWorkout(record) else { return }
            }
            guard await store.waitUntilSaved(), defaults.string(forKey: Self.ownerKey) == owner.uuidString else { return }
            accepted = defaults.stringArray(forKey: Self.acceptedKey) ?? []
            if !accepted.contains(key) { accepted.append(key) }
            defaults.set(accepted, forKey: Self.acceptedKey)
        }
        if defaults.string(forKey: Self.sentKey) == key { revokeOffline(); applyWatchPolicy(store) }
        if action != .acknowledge {
            transferNote = "Watch workout saved. Open workout history to review it."
        }
        if WCSession.default.activationState == .activated {
            WCSession.default.transferUserInfo(["accepted": key])
        }
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard file.metadata?["kind"] as? String == "result",
              let bytes = try? Data(contentsOf: file.fileURL), bytes.count <= 20_000_000,
              let run = try? JSONDecoder().decode(OfflineRecording.self, from: bytes) else { return }
        Task { @MainActor in await self.imported(run) }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        guard fileTransfer.file.metadata?["kind"] as? String == "plan" else { return }
        try? FileManager.default.removeItem(at: fileTransfer.file.fileURL)
        guard error != nil, let id = fileTransfer.file.metadata?["id"] as? String else { return }
        Task { @MainActor in
            if UserDefaults.standard.string(forKey: Self.sentKey) == id {
                self.transferNote = "Transfer interrupted. Send the workout again."
            }
        }
    }
}
