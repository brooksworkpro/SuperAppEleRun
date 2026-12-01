import SwiftUI

struct WorkoutEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let original: WorkoutRecord
    let endingSession: Bool
    @State private var title: String
    @State private var date: Date
    @State private var minutes: Double
    @State private var distance: String
    @State private var effort: Effort
    @State private var note: String
    @State private var feeling: WorkoutFeeling?
    @State private var validation: String?
    @State private var deleteConfirmation = false
    @State private var celebrationMessage: String?
    @State private var rewardBatch: RunnerRevealBatch?
    @State private var pendingLevelMessage: String?
    @State private var distanceUnits = RunUnits.metric
    @State private var distancePrepared = false
    private var distanceUnit: String { distanceUnits == .imperial ? "mi" : "km" }
    private var originalDistanceText: String {
        original.distanceKM.map { String(format: "%.3f", distanceUnits == .imperial ? $0 / 1.609344 : $0) } ?? ""
    }

    init(record: WorkoutRecord = WorkoutRecord(date: Date(), title: "Walk & jog", seconds: 1200, effort: .moderate), endingSession: Bool = false) {
        original = record
        self.endingSession = endingSession
        _title = State(initialValue: record.title)
        _date = State(initialValue: record.date)
        _minutes = State(initialValue: record.seconds / 60)
        _distance = State(initialValue: record.distanceKM.map { String(format: "%.3f", $0) } ?? "")
        _effort = State(initialValue: record.effort)
        _note = State(initialValue: record.note)
        _feeling = State(initialValue: record.training?.feeling)
    }
    private var existing: Bool { store.state.workouts.contains { $0.id == original.id } }

    var body: some View {
        NavigationStack {
            Form {
                if endingSession { finishHero }
                details
                if let capture = original.capture { WorkoutCaptureSection(capture: capture) }
                effortSection
                if original.training != nil { trainingSection }
                if existing && !store.state.isDemo && store.health.isAvailable { healthSection }
                Section("Your notes") { TextField("Something to remember", text: $note, axis: .vertical).lineLimit(2...5) }
                if endingSession { factSection }
                if let validation { Section { Text(validation).foregroundStyle(.red) } }
                Section {
                    PrimaryButton(title: endingSession ? "Finished" : "Save workout", symbol: "checkmark", action: save)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                if existing {
                    Section { Button("Delete workout", role: .destructive) { deleteConfirmation = true } }
                }
            }
            .navigationTitle(endingSession ? "You made it happen." : existing ? "Edit workout" : "Log a workout")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard !distancePrepared else { return }
                distanceUnits = store.preferences.units
                distance = originalDistanceText
                distancePrepared = true
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(endingSession ? "Back" : "Cancel") { dismiss() } }
            }
            .confirmationDialog("Delete this workout?", isPresented: $deleteConfirmation, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteWorkout(original.id); dismiss() }
                Button("Cancel", role: .cancel) { }
            }
            .alert("Look at you go!", isPresented: Binding(
                get: { celebrationMessage != nil }, set: { if !$0 { celebrationMessage = nil } }
            )) { Button("Celebrate & continue") { dismiss() } }
            message: { Text(celebrationMessage ?? "") }
            .fullScreenCover(item: $rewardBatch, onDismiss: finishRewards) { batch in
                RunnerUnlockReveal(batch: batch)
            }
            .alert("Apple Health", isPresented: Binding(get: { store.health.exportMessage != nil }, set: { if !$0 { store.health.exportMessage = nil } })) {
                Button("OK", role: .cancel) { store.health.exportMessage = nil }
            } message: { Text(store.health.exportMessage ?? "") }
        }
    }

    private var finishHero: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 48)).foregroundStyle(RunStyle.orange)
                Text("One workout. A vote for you.").font(.title2.bold())
                Text("Review what you did, add your distance, and save it to your journey.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text((original.capture?.distanceMeters ?? 0) > 0 ? "GPS estimates are included below. Correct distance or active time if needed; your original route stays unchanged." : "No usable GPS distance was recorded. Add a known treadmill or tracker distance below, or leave it blank.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical, 10)
        }
    }

    private var details: some View {
        Section("Your reviewed workout") {
            TextField("Workout name", text: $title)
            DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
            HStack {
                Text("Active time")
                Spacer()
                TextField("Minutes", value: $minutes, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                Text("min").foregroundStyle(.secondary)
            }
            HStack {
                Text("Distance")
                Spacer()
                TextField("Optional", text: $distance).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                Text(distanceUnit).foregroundStyle(.secondary)
            }
        }
    }

    private var effortSection: some View {
        Section("How hard did it feel overall?") {
            Picker("Effort", selection: $effort) {
                ForEach(Effort.allCases) { item in Text(item.rawValue).tag(item) }
            }.pickerStyle(.segmented)
            Text(effort.guidance).font(.subheadline)
            Text("\(Int(max(0, minutes * effort.multiplier))) heart minutes · based on your reported overall intensity. Light = 0, moderate = 1×, vigorous = 2× active minutes. Warm-up and recovery may be light; choose the overall value conservatively.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var trainingSection: some View {
        Section("How did this session feel?") {
            Picker("Workout rating", selection: $feeling) {
                Text("Skip rating").tag(Optional<WorkoutFeeling>.none)
                ForEach(WorkoutFeeling.allCases) { Text($0.title).tag(Optional($0)) }
            }
            Text("This rating adapts your next plan separately from heart-minute intensity. Easy or comfortable sessions may progress slowly; hard or too-much ratings ease it back. Skipping a rating never advances the plan.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var healthSection: some View {
        Section("Apple Health") {
            Button {
                guard let saved = store.state.workouts.first(where: { $0.id == original.id }) else { return }
                Task { await store.health.export(saved) }
            } label: {
                HStack {
                    Label("Save saved version to Apple Health", systemImage: "heart")
                    Spacer()
                    if store.health.busy { ProgressView() }
                }
            }.disabled(store.health.busy)
            Text("Save your edits here first, then reopen this workout to export the saved version. Exporting again updates the same EleRun workout. Real routes are not retimed if you edit the date or active time.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var factSection: some View {
        let fact = HealthFacts.fact(id: original.id, minutes: minutes)
        return Section("A little science for your finish") {
            VStack(alignment: .leading, spacing: 9) {
                Label(fact.title, systemImage: "sparkles").font(.headline).foregroundStyle(RunStyle.orange)
                Text(fact.body).font(.subheadline)
                Link("\(fact.source) ↗", destination: fact.url).font(.caption)
            }.padding(.vertical, 5)
        }
    }

    private func save() {
        let input = distance.trimmingCharacters(in: .whitespacesAndNewlines)
        let entered = Double(input.replacingOccurrences(of: ",", with: "."))
        let parsedDistance = entered.map { distanceUnits == .imperial ? $0 * 1.609344 : $0 }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              minutes.isFinite, minutes >= 1.0 / 60, minutes <= 1440 else {
            validation = "Add a workout name and an active time from 1 second to 24 hours."; return
        }
        if !input.isEmpty && (parsedDistance == nil || !parsedDistance!.isFinite || parsedDistance! <= 0 || parsedDistance! > 500) {
            validation = "Enter a distance above 0 and up to \(distanceUnits == .imperial ? "310.68 mi" : "500 km"), or leave it blank."; return
        }
        var record = original
        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        record.date = date; record.seconds = minutes * 60
        let unchangedDistance = distance == originalDistanceText
        record.distanceKM = unchangedDistance ? original.distanceKM : parsedDistance
        record.distanceWasEdited = original.distanceWasEdited == true || (!unchangedDistance && original.capture != nil)
        record.effort = effort; record.note = note
        record.training?.feeling = feeling
        if store.saveWorkout(record, endingSession: endingSession) {
            let message = store.celebration
            store.celebration = nil
            let pending = store.runnerVault.pending
            if !store.state.isDemo && !pending.isEmpty {
                pendingLevelMessage = message
                rewardBatch = RunnerRevealBatch(items: pending)
            } else if let message {
                celebrationMessage = message
            } else { dismiss() }
        } else {
            validation = store.errorMessage ?? "This workout could not be saved. Your review is still here; please try again."
        }
    }

    private func finishRewards() {
        if let message = pendingLevelMessage {
            pendingLevelMessage = nil
            celebrationMessage = message
        } else { dismiss() }
    }
}

struct HealthFact {
    let title: String
    let body: String
    let source: String
    let url: URL
}

enum HealthFacts {
    static let aha = URL(string: "https://www.heart.org/en/healthy-living/exercise-and-physical-activity/fitness-basics/aha-recs-for-physical-activity-in-adults")!
    static let who = URL(string: "https://www.who.int/europe/publications/i/item/9789240014886")!
    static func fact(id: UUID, minutes: Double) -> HealthFact {
        let facts: [(String, String, String, URL)] = [
            ("Small bouts, real value.", "Your \(Int(minutes)) active minutes are part of a bigger picture. WHO guidance no longer requires activity to happen in 10-minute bouts to count.", "WHO · 2020 guidelines", who),
            ("Walking belongs here.", "Brisk walking can be moderate-intensity activity. You don't have to run fast for movement to count toward the weekly activity recommendation.", "American Heart Association", aha),
            ("Your heart likes consistency.", "The AHA recommends spreading activity through the week. One repeatable session is a building block, not a race against anyone else.", "American Heart Association", aha),
            ("Talk is a useful tool.", "At moderate effort you can usually talk, but not sing. This simple check helps put your \(Int(minutes))-minute session into context without needing a pace target.", "American Heart Association", aha),
            ("Not all wins are on a watch.", "Regular activity is associated with better sleep, thinking, and quality of life. A single workout can't guarantee those changes, but it can help build the habit.", "American Heart Association", aha),
            ("Every kind of movement counts.", "Walking for transport, household activity, and planned exercise all contribute to an active life. Today's \(Int(minutes)) minutes are one part of that picture.", "WHO · 2020 guidelines", who),
            ("More isn't always the next step.", "The AHA recommends increasing amount and intensity gradually. Repeating a comfortable workout can be a good choice; you don't have to beat today tomorrow.", "American Heart Association", aha),
            ("A heart-minute is a comparison.", "For weekly targets, one vigorous minute is treated as two moderate minutes. It's a guideline equivalence, not a claim that your heart has become twice as healthy.", "WHO · 2020 guidelines", who),
            ("Beyond cardio.", "WHO also recommends muscle-strengthening activity on at least two days a week. A balanced routine is bigger than the distance in your running log.", "WHO · 2020 guidelines", who),
            ("Start where you are.", "WHO's message is simple: some activity is better than none. Your \(Int(minutes))-minute session doesn't need to look like someone else's to be worthwhile.", "WHO · 2020 guidelines", who),
            ("Break up the sitting.", "WHO recommends limiting sedentary time. Even replacing sitting with light movement can be useful, beyond the workouts that earn heart minutes.", "WHO · 2020 guidelines", who),
            ("Pace isn't a diagnosis.", "The same pace can feel different on different days. The talk test helps you judge effort rather than chasing a speed your body doesn't need today.", "American Heart Association", aha)
        ]
        let index = id.uuidString.utf8.reduce(0) { $0 + Int($1) } % facts.count
        let item = facts[index]
        return HealthFact(title: item.0, body: item.1, source: item.2, url: item.3)
    }
}
