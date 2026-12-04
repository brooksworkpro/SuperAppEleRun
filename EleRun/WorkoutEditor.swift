import SwiftUI

struct WorkoutEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let original: WorkoutRecord
    let endingSession: Bool
    private let goAgain: ((WorkoutRecord) -> Void)?
    @State private var repeatRequest: WorkoutRecord?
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
    private let distanceUnits: RunUnits
    @State private var savedWorkout: WorkoutRecord?
    @State private var newUnlocks: [RunnerUnlockStep] = []
    @State private var newMedals: [RunBadge] = []
    private var distanceUnit: String { distanceUnits.distanceSymbol }
    private var distanceScale: Double { distanceUnits.distanceValue(1) }
    private var originalDistanceText: String {
        original.completedDistanceKM.map {
            distanceUnits.distanceValue($0).formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
        } ?? ""
    }
    private var enteredDistance: Double? {
        let input = distance.trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(input.replacingOccurrences(of: ",", with: "."))
    }
    private var reviewedDistanceKM: Double? {
        distance == originalDistanceText ? original.completedDistanceKM
            : enteredDistance.map { $0 * distanceUnits.metersPerDistance / 1000 }
    }

    init(record: WorkoutRecord, units: RunUnits, endingSession: Bool = false,
         goAgain: ((WorkoutRecord) -> Void)? = nil) {
        original = record
        self.goAgain = goAgain
        distanceUnits = units
        self.endingSession = endingSession
        _title = State(initialValue: record.title)
        _date = State(initialValue: record.date)
        _minutes = State(initialValue: record.seconds / 60)
        _distance = State(initialValue: record.completedDistanceKM.map {
            units.distanceValue($0).formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
        } ?? "")
        _effort = State(initialValue: record.effort)
        _note = State(initialValue: record.note)
        _feeling = State(initialValue: record.training?.feeling)
    }
    private var existing: Bool { store.state.workouts.contains { $0.id == original.id } }

    var body: some View {
        NavigationStack {
            Form {
                if let savedWorkout {
                    WorkoutSavedMoment(workout: savedWorkout, unlocks: newUnlocks, medals: newMedals,
                                       levelMessage: pendingLevelMessage, done: { dismiss() },
                                       goAgain: { prepareRepeat(savedWorkout) })
                } else {
                    reviewSections
                }
            }
            .navigationTitle(savedWorkout != nil ? "Workout saved" : endingSession ? "You made it happen." : existing ? "Edit workout" : "Log a workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(savedWorkout != nil ? "Done" : endingSession ? "Back" : "Cancel") { dismiss() }
                }
            }
            .sheet(item: $repeatRequest) { WorkoutFlowView(repeating: $0) }
            .confirmationDialog("Delete this workout?", isPresented: $deleteConfirmation, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteWorkout(original.id); dismiss() }
                Button("Cancel", role: .cancel) { }
            }
            .alert("Journey updated", isPresented: Binding(
                get: { celebrationMessage != nil }, set: { if !$0 { celebrationMessage = nil } }
            )) { Button("Continue") { dismiss() } }
            message: { Text(celebrationMessage ?? "") }
            .fullScreenCover(item: $rewardBatch, onDismiss: finishRewards) { batch in
                RunnerUnlockReveal(batch: batch)
            }
            .alert("Apple Health", isPresented: Binding(get: { store.health.exportMessage != nil }, set: { if !$0 { store.health.exportMessage = nil } })) {
                Button("OK", role: .cancel) { store.health.exportMessage = nil }
            } message: { Text(store.health.exportMessage ?? "") }
        }
    }

    private func prepareRepeat(_ workout: WorkoutRecord) {
        if let goAgain {
            goAgain(workout)
            dismiss()
        } else {
            repeatRequest = workout
        }
    }

    @ViewBuilder private var reviewSections: some View {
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
            if store.state.activeSession == nil && !store.safetyHold {
                Section {
                    Button { prepareRepeat(original) } label: { Label("Go again", systemImage: "arrow.clockwise") }
                        .accessibilityIdentifier("workout.historyGoAgain")
                }
            }
            Section { Button("Delete workout", role: .destructive) { deleteConfirmation = true } }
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
                if let capture = original.capture,
                   let climbing = WorkoutElevation(capture: capture).summary(units: distanceUnits) {
                    Text(climbing).font(.subheadline)
                }
                if let reason = original.training?.plan?.reason {
                    Text(reason).font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.vertical, 10)
        }
    }

    private var details: some View {
        Section("Your reviewed workout") {
            if store.state.isDemo && existing {
                Text("You’re viewing the sample journey. Distances below are calculated from this workout’s saved value.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Workout name", text: $title)
            DatePicker("Date", selection: $date.selectionFeedback(), in: ...Date(), displayedComponents: .date)
            HStack {
                Text("Active time")
                Spacer()
                TextField("Minutes", value: $minutes, format: .number.precision(.fractionLength(0)))
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                Text("min").foregroundStyle(.secondary)
            }
            if let kilometers = reviewedDistanceKM, kilometers.isFinite, kilometers >= 0 {
                LabeledContent("Total distance", value: distanceUnits.completedDistance(kilometers))
                    .accessibilityIdentifier("workout.completedDistance")
                if kilometers > 0, minutes.isFinite, minutes > 0 {
                    LabeledContent("Average pace", value: distanceUnits.pace(seconds: minutes * 60, kilometers: kilometers))
                }
            }
            HStack {
                Text("Edit distance")
                Spacer()
                TextField("Optional", text: $distance).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("workout.distanceInput")
                Text(distanceUnit).foregroundStyle(.secondary)
            }
        }
    }

    private var effortSection: some View {
        Section("How hard did it feel overall?") {
            Picker("Effort", selection: $effort.selectionFeedback()) {
                ForEach(Effort.allCases) { item in Text(item.rawValue).tag(item) }
            }.pickerStyle(.segmented)
            Text(effort.guidance).font(.subheadline)
            Text("\(Int(max(0, minutes * effort.multiplier))) activity minutes · moderate minutes count once; vigorous minutes count twice. Light activity stays in your journal but does not add to this total. Your rating covers the whole session, including easier warm-up and recovery time.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var trainingSection: some View {
        Section("How did this session feel?") {
            if let reason = original.training?.plan?.reason {
                Text(reason).font(.subheadline).foregroundStyle(.secondary)
            }
            Picker("Workout rating", selection: $feeling.selectionFeedback()) {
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
                    Label("Save workout to Apple Health", systemImage: "heart")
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
        let parsedDistance = reviewedDistanceKM
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              minutes.isFinite, minutes >= 1.0 / 60, minutes <= 1440 else {
            validation = "Add a workout name and an active time from 1 second to 24 hours."; return
        }
        if distance != originalDistanceText && !input.isEmpty {
            guard let parsedDistance, parsedDistance.isFinite, parsedDistance > 0, parsedDistance <= 500 else {
                let maximum = ((500 * distanceScale * 1000).rounded(.down) / 1000)
                    .formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
                validation = "Enter a distance above 0 and up to \(maximum) \(distanceUnit), or leave it blank. Decimals are welcome."; return
            }
        }
        var record = original
        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        record.date = date; record.seconds = minutes * 60
        let unchangedDistance = distance == originalDistanceText
        record.distanceKM = parsedDistance
        record.distanceWasEdited = original.distanceWasEdited == true || (!unchangedDistance && original.capture != nil)
        record.effort = effort; record.note = note
        record.training?.feeling = feeling
        let wasExisting = existing
        let oldVault = store.runnerVault
        let oldUnlocks = Set(RunnerUnlockPath.all.filter { oldVault.hasUnlocked($0.id) }.map(\.id))
        let oldMedals = Set(RunBadge.badges(store: store).filter(\.earned).map(\.id))
        if store.saveWorkout(record, endingSession: endingSession) {
            let message = store.celebration
            store.celebration = nil
            if endingSession || !wasExisting {
                if !store.state.isDemo {
                    let vault = store.runnerVault
                    newUnlocks = RunnerUnlockPath.all.filter { !oldUnlocks.contains($0.id) && vault.hasUnlocked($0.id) }
                    newMedals = RunBadge.badges(store: store).filter { $0.earned && !oldMedals.contains($0.id) }
                    pendingLevelMessage = message
                }
                savedWorkout = record
                return
            }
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
    static let aha = ResearchSources.aha
    static let who = ResearchSources.who
    static func fact(id: UUID, minutes: Double) -> HealthFact {
        let facts: [(String, String, String, URL)] = [
            ("Short periods count", "WHO’s 2020 guidelines removed the requirement for activity to last at least 10 minutes to count toward the weekly recommendation.", "WHO · 2020 guidelines", who),
            ("Walking can be moderate activity", "The American Heart Association lists brisk walking as an example of moderate aerobic activity. How hard it feels matters; speed alone does not determine your effort.", "American Heart Association", aha),
            ("Spread activity through the week", "The AHA recommends at least 150 minutes of moderate activity, 75 minutes of vigorous activity, or a combination, preferably spread throughout the week.", "American Heart Association", aha),
            ("Use talking to judge effort", "During moderate activity you breathe harder but can still talk. During vigorous activity, talking becomes much harder.", "American Heart Association", aha),
            ("Benefits beyond fitness", "The AHA reports that regular physical activity can help sleep, thinking and quality of life. One workout does not guarantee these changes.", "American Heart Association", aha),
            ("Activity is not limited to exercise", "WHO includes walking for transport, household tasks, work and leisure activity in its definition of physical activity.", "WHO · 2020 guidelines", who),
            ("Increase gradually", "The AHA recommends increasing the amount and intensity of activity gradually, especially when you are starting to be more active.", "American Heart Association", aha),
            ("How activity minutes add up", "The adult guideline treats one vigorous minute as equivalent to two moderate minutes. EleRun applies that conversion to the effort you report for the session.", "WHO · 2020 guidelines", who),
            ("Include strength activity", "WHO recommends muscle-strengthening activities involving all major muscle groups on at least two days each week, in addition to aerobic activity.", "WHO · 2020 guidelines", who),
            ("Some activity is better than none", "WHO recommends starting with small amounts of activity and gradually increasing the frequency, intensity and duration over time.", "WHO · 2020 guidelines", who),
            ("Spend less time sitting", "WHO recommends limiting sedentary time. Replacing sitting with physical activity of any intensity, including light activity, provides health benefits.", "WHO · 2020 guidelines", who),
            ("Balance matters as you get older", "For adults aged 65 and over, WHO recommends activities that combine balance and strength on at least three days each week to support function and help prevent falls.", "WHO · 2020 guidelines", who)
        ]
        let index = id.uuidString.utf8.reduce(0) { $0 + Int($1) } % facts.count
        let item = facts[index]
        return HealthFact(title: item.0, body: item.1, source: item.2, url: item.3)
    }
}
