import SwiftUI

struct WorkoutEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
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

    private var reviewedTiming: WorkoutRecord {
        var workout = original
        workout.date = date
        if minutes.isFinite, minutes >= 0, minutes <= 1440 {
            workout.seconds = minutes * 60
        }
        if date != original.date { workout.endedAt = nil }
        return workout
    }

    private var reviewedSummary: WorkoutRecord {
        var workout = reviewedTiming
        workout.title = title
        workout.distanceKM = reviewedDistanceKM
        workout.distanceWasEdited = original.distanceWasEdited == true || (distance != originalDistanceText && original.capture != nil)
        workout.effort = effort
        return workout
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
                                       levelMessage: pendingLevelMessage,
                                       goAgain: { prepareRepeat(savedWorkout) })
                } else {
                    reviewSections
                }
            }
            .scrollContentBackground(.hidden)
            .background(RunStyle.canvas(scheme))
            .listSectionSpacing(RunStyle.sectionSpacing)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { completionAction }
            .navigationTitle(savedWorkout != nil ? "Workout saved" : endingSession ? "Review workout" : existing ? "Edit workout" : "Log a workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { AppBackButton() }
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

    private var completionAction: some View {
        VStack(alignment: .leading, spacing: 12) {
            if savedWorkout == nil, let validation {
                Text(validation).font(.caption).foregroundStyle(.red)
            }
            if savedWorkout != nil {
                PrimaryButton(title: "Done", symbol: "checkmark") { dismiss() }
                    .accessibilityIdentifier("workout.savedContinue")
            } else {
                PrimaryButton(title: "Save workout", symbol: "checkmark", action: save)
                    .accessibilityIdentifier("workout.save")
            }
        }.padding(.horizontal, 20).padding(.vertical, 12)
            .background(.ultraThinMaterial)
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
        finishHero
        Section {
            WorkoutSummaryGrid(workout: reviewedSummary, units: distanceUnits).runCard()
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
        if let capture = original.capture { WorkoutCaptureSection(capture: capture) }
        details
        effortSection
        if original.training != nil { trainingSection }
        if existing && !store.state.isDemo && store.health.isAvailable { healthSection }
        Section("Your notes") { TextField("Something to remember", text: $note, axis: .vertical).lineLimit(2...5) }
        if endingSession { factSection }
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
            WorkoutDistanceHero(workout: reviewedSummary, units: distanceUnits)
            if endingSession {
                Text((original.capture?.distanceMeters ?? 0) > 0 ? "Edit GPS distance or time. Your route stays unchanged." : "No GPS distance. Enter a known distance or leave blank.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    private var details: some View {
        Section("Your reviewed workout") {
            if store.state.isDemo && existing {
                Text("Sample workout.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Workout name", text: Binding(
                get: { WorkoutKind.displayName(title) }, set: { title = $0 }
            ))
            DatePicker("Date", selection: $date.selectionFeedback(), in: ...Date(), displayedComponents: .date)
            WorkoutClockTimes(workout: reviewedTiming, includesDate: false)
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
            Text("\(Int(max(0, minutes * effort.multiplier))) activity minutes. Moderate counts once; vigorous twice; light adds none. Rate the whole workout.")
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
            Text("Your rating fine-tunes the next plan. Skipping it is fine.")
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
            Text("Save edits before exporting. Re-exporting updates the same workout. Edited times don’t change your route.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var factSection: some View {
        let fact = HealthFacts.fact(id: original.id, minutes: minutes)
        return Section("Activity facts") {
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
                validation = "Enter a distance above 0, up to \(maximum) \(distanceUnit), or leave blank."; return
            }
        }
        var record = reviewedTiming
        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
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
            ("Short periods count", "WHO counts activity of any duration toward weekly totals.", "WHO · 2020 guidelines", who),
            ("Walking can be moderate activity", "AHA lists brisk walking as moderate activity. Judge effort, not speed alone.", "American Heart Association", aha),
            ("Spread activity through the week", "AHA: 150 moderate or 75 vigorous minutes weekly, or a mix. Spread them through the week.", "American Heart Association", aha),
            ("Use talking to judge effort", "Moderate: you can talk. Vigorous: talking is harder.", "American Heart Association", aha),
            ("Benefits beyond fitness", "Regular activity can support sleep, thinking, and quality of life.", "American Heart Association", aha),
            ("Activity is not limited to exercise", "Walking, housework, work, and leisure activity all count.", "WHO · 2020 guidelines", who),
            ("Increase gradually", "AHA recommends increasing activity gradually, especially when starting out.", "American Heart Association", aha),
            ("How activity minutes add up", "One vigorous minute counts as two moderate minutes. EleRun uses your reported effort.", "WHO · 2020 guidelines", who),
            ("Include strength activity", "WHO recommends strength work for major muscles at least twice weekly.", "WHO · 2020 guidelines", who),
            ("Some activity is better than none", "Start small. Build up gradually.", "WHO · 2020 guidelines", who),
            ("Spend less time sitting", "Replace sitting with movement, including light activity.", "WHO · 2020 guidelines", who),
            ("Balance matters as you get older", "For ages 65+, WHO recommends balance and strength activities three days weekly. These support daily function and help prevent falls.", "WHO · 2020 guidelines", who)
        ]
        let index = id.uuidString.utf8.reduce(0) { $0 + Int($1) } % facts.count
        let item = facts[index]
        return HealthFact(title: item.0, body: item.1, source: item.2, url: item.3)
    }
}
