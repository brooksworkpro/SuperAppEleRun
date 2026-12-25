import SwiftUI

struct WorkoutEditor: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: WorkoutSaveDraft
    @State private var validation: String?
    @State private var validationAttempt = 0
    @State private var deleteConfirmation = false
    @State private var celebrationMessage: String?
    @State private var rewardBatch: RunnerRevealBatch?
    @State private var pendingLevelMessage: String?
    @State private var savedReceipt: WorkoutSaveReceipt?
    private var existing: Bool { store.state.workouts.contains { $0.id == draft.original.id } }

    init(record: WorkoutRecord, units: RunUnits) {
        _draft = State(initialValue: WorkoutSaveDraft(record: record, units: units))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let receipt = savedReceipt {
                    WorkoutSummaryView(workoutID: receipt.workoutID, receipt: receipt)
                } else {
                    editor
                }
            }
            .confirmationDialog("Delete this workout?", isPresented: $deleteConfirmation, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deleteWorkout(draft.original.id); dismiss() }
                Button("Cancel", role: .cancel) { }
            }
            .alert("Journey updated", isPresented: Binding(
                get: { celebrationMessage != nil }, set: { if !$0 { celebrationMessage = nil } }
            )) { Button("Continue") { dismiss() } }
            message: { Text(celebrationMessage ?? "") }
            .fullScreenCover(item: $rewardBatch, onDismiss: finishRewards) { batch in
                RunnerUnlockReveal(batch: batch)
            }
        }.emberScreen()
    }

    private var editor: some View {
        Form {
            details
            effortSection
            if draft.original.training != nil { trainingSection }
            Section("Your notes") {
                TextField("Something to remember", text: $draft.note, axis: .vertical).lineLimit(2...5)
                    .accessibilityLabel("Your notes")
            }.emberSection()
            if existing {
                Section { Button("Delete workout", role: .destructive) { deleteConfirmation = true } }.emberSection()
            }
        }
        .emberList().scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        .navigationTitle(existing ? "Edit workout" : "Log a workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
    }

    private var saveBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let validation { FormErrorMessage(message: validation, attempt: validationAttempt, font: RunType.caption) }
            PrimaryButton(title: "Save workout", symbol: "checkmark", action: save)
                .accessibilityIdentifier("workout.save")
        }.padding(.horizontal, 20).padding(.vertical, 12).background { CanvasBarBackground() }
    }

    private var details: some View {
        Section("Your reviewed workout") {
            if store.state.isDemo && existing {
                Text("Sample workout.").font(RunType.caption).foregroundStyle(.secondary)
            }
            TextField("Workout name", text: Binding(
                get: { WorkoutKind.displayName(draft.title) }, set: { draft.title = $0 }
            ))
            .accessibilityLabel("Workout name")
            .formFieldError(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? validation : nil, value: draft.title)
            DatePicker("Date", selection: $draft.date.selectionFeedback(), in: ...Date(), displayedComponents: .date)
            WorkoutClockTimes(workout: draft.reviewedTiming, includesDate: false)
            AdaptiveRow {
                Text("Active time")
                Spacer(minLength: 0)
                HStack {
                    TextField("Minutes", value: $draft.minutes, format: .number.precision(.fractionLength(0)))
                        .keyboardType(.numberPad).multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                        .accessibilityLabel("Active time in minutes")
                        .formFieldError(!draft.minutes.isFinite || draft.minutes < 1.0 / 60 || draft.minutes > 1440 ? validation : nil,
                                        value: draft.minutes.formatted(.number.precision(.fractionLength(0))))
                    Text("min").foregroundStyle(.secondary)
                }
            }
            distanceFields
        }.emberSection()
    }

    @ViewBuilder private var distanceFields: some View {
        if let kilometers = draft.reviewedDistanceKM, kilometers.isFinite, kilometers >= 0 {
            LabeledContent("Total distance", value: draft.units.completedDistance(kilometers))
                .accessibilityIdentifier("workout.completedDistance")
            if kilometers > 0, draft.minutes.isFinite, draft.minutes > 0 {
                LabeledContent("Average pace", value: draft.units.pace(seconds: draft.minutes * 60, kilometers: kilometers))
            }
        }
        AdaptiveRow {
            Text("Edit distance")
            Spacer(minLength: 0)
            HStack {
                TextField("Optional", text: $draft.distance).keyboardType(.decimalPad)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .accessibilityLabel("Edit distance")
                    .accessibilityIdentifier("workout.distanceInput")
                    .formFieldError(draft.distanceValidation, value: draft.distance)
                Text(draft.units.distanceSymbol).foregroundStyle(.secondary)
            }
        }
    }

    private var effortSection: some View {
        Section("How hard did it feel overall?") {
            Picker("Effort", selection: $draft.effort.selectionFeedback()) {
                ForEach(Effort.allCases) { item in Text(item.rawValue).tag(item) }
            }.pickerStyle(.segmented)
            Text(draft.effort.guidance).font(RunType.subheadline)
            Text("\(Int(max(0, draft.minutes * draft.effort.multiplier))) activity minutes. Moderate counts once; vigorous twice; light adds none. Rate the whole workout.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }.emberSection()
    }

    private var trainingSection: some View {
        Section("How did this session feel?") {
            if let reason = draft.original.training?.plan?.reason {
                Text(reason).font(RunType.subheadline).foregroundStyle(.secondary)
            }
            Picker("Workout rating", selection: $draft.feeling.selectionFeedback()) {
                Text("Skip rating").tag(Optional<WorkoutFeeling>.none)
                ForEach(WorkoutFeeling.allCases) { Text($0.title).tag(Optional($0)) }
            }
            Text("Your rating fine-tunes the next plan. Skipping it is fine.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }.emberSection()
    }

    private func save() {
        validation = nil
        defer { if validation != nil { validationAttempt += 1 } }
        switch draft.save(in: store) {
        case .failure(let failure): validation = failure.message
        case .success(let receipt):
            if receipt.showsSummary { savedReceipt = receipt; return }
            if !receipt.pendingRewards.isEmpty {
                pendingLevelMessage = receipt.levelMessage
                rewardBatch = RunnerRevealBatch(items: receipt.pendingRewards)
            } else if let message = receipt.levelMessage { celebrationMessage = message }
            else { dismiss() }
        }
    }

    private func finishRewards() {
        if let message = pendingLevelMessage {
            pendingLevelMessage = nil
            celebrationMessage = message
        } else { dismiss() }
    }
}
