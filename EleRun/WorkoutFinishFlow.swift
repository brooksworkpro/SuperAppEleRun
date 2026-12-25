import SwiftUI

struct WorkoutFinishFlow: View {
    @Environment(EleRunStore.self) private var store
    @Environment(TipJarStore.self) private var tips
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var draft: WorkoutSaveDraft
    @State private var stepIndex = 0
    @State private var chosenEffort: Effort?
    @State private var validation: String?
    @State private var validationAttempt = 0
    @State private var receipt: WorkoutSaveReceipt?
    @State private var tipAsk = false
    @State private var tipJar = false
    @State private var choseTip = false
    @State private var colorway: AppColorway?
    private let goAgain: (WorkoutRecord) -> Void
    private enum Step: Hashable { case distance, effort, session }
    private var steps: [Step] {
        var result: [Step] = draft.original.capture?.recordedDistanceKM == nil ? [.distance, .effort] : [.effort]
        if draft.original.training != nil { result.append(.session) }
        return result
    }
    private var step: Step { steps[stepIndex] }

    init(record: WorkoutRecord, units: RunUnits, goAgain: @escaping (WorkoutRecord) -> Void) {
        _draft = State(initialValue: WorkoutSaveDraft(record: record, units: units))
        self.goAgain = goAgain
    }

    var body: some View {
        NavigationStack {
            if let receipt {
                WorkoutSummaryView(workoutID: receipt.workoutID, receipt: receipt, goAgain: { workout in
                    goAgain(workout)
                    dismiss()
                }, done: finishSummary)
            } else {
                questions
            }
        }.emberScreen()
            .fullScreenCover(item: $colorway, onDismiss: continueSummary) { ColorwayMoment(theme: $0) }
            .sheet(isPresented: $tipAsk, onDismiss: finishTipAsk) {
                FirstWeekTipAsk(leaveTip: { choseTip = true; tipAsk = false }, notNow: { tipAsk = false })
            }
            .sheet(isPresented: $tipJar, onDismiss: { dismiss() }) {
                NavigationStack {
                    TipJarView().toolbar {
                        ToolbarItem(placement: .topBarLeading) { AppBackButton { tipJar = false } }
                    }
                }
            }
    }

    private func finishSummary() {
        if let theme = store.claimNewColorway() { colorway = theme }
        else { continueSummary() }
    }
    private func continueSummary() {
        guard let receipt,
              store.qualifiesForFirstWeekTipAsk(after: receipt.workoutID, hasTipped: tips.hasCompletedTipOnDevice),
              store.markFirstWeekTipAskShown() else { dismiss(); return }
        tipAsk = true
    }
    private func finishTipAsk() {
        if choseTip, store.state.activeSession == nil { tipJar = true }
        else { dismiss() }
    }

    private var questions: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                topLine
                if let validation { FormErrorMessage(message: validation, attempt: validationAttempt, font: RunType.footnote) }
                switch step {
                case .distance: distanceStep
                case .effort: effortStep
                case .session: sessionStep
                }
            }.padding(20)
                .background(alignment: .top) { AmbientGlow() }
        }
        .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .scrollToFormError(attempt: validationAttempt)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { AppBackButton(action: back) }
            ToolbarItem(placement: .principal) {
                Text("\(stepIndex + 1) of \(steps.count)").font(RunType.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var topLine: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(WorkoutKind.displayName(draft.original.title)) · \(WorkoutRecord.clock(draft.original.seconds)) · \(draft.units.completedDistance(draft.reviewedDistanceKM))")
                .font(RunType.footnote).foregroundStyle(.secondary)
            if step == .session, let chosenEffort {
                Text("\(chosenEffort.rawValue) · \(Int(draft.original.seconds / 60 * chosenEffort.multiplier)) activity minutes")
                    .font(RunType.headline)
            }
        }
    }

    private var distanceStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("How far did you go?").font(RunType.largeTitle)
            HStack {
                TextField("Distance", text: $draft.distance).keyboardType(.decimalPad).font(RunType.title)
                    .accessibilityLabel("Distance")
                    .accessibilityIdentifier("workout.distanceInput")
                    .formFieldError(draft.distanceValidation, value: draft.distance)
                Text(draft.units.distanceSymbol).foregroundStyle(.secondary)
            }.emberCard()
            Button("Continue", action: continueDistance).buttonStyle(PrimaryButtonStyle())
            Button("Skip") { draft.distance = ""; advance() }.buttonStyle(SecondaryButtonStyle())
        }
    }

    private var effortStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How hard was it?").font(RunType.largeTitle)
            Text("Rate the whole workout.").font(RunType.body).foregroundStyle(.secondary)
            ForEach(Effort.allCases) { effort in effortCard(effort) }
            Text("Your answer sets this workout’s activity minutes.")
                .font(RunType.footnote).foregroundStyle(.secondary)
        }
    }

    private func effortCard(_ effort: Effort) -> some View {
        let selected = chosenEffort == effort
        return Button {
            chosenEffort = effort
            draft.effort = effort
            if draft.original.training != nil { advance() }
            else { save(feeling: nil) }
        } label: {
            HStack(spacing: 20) {
                intensityGlyph(effort)
                VStack(alignment: .leading, spacing: 8) {
                    Text(effort.rawValue).font(RunType.headline)
                    Text(effort.guidance).font(RunType.subheadline)
                }
                Spacer(minLength: 0)
            }.padding(20).frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                .foregroundStyle(selected ? RunStyle.canvas(scheme) : RunStyle.primaryText)
                .background(selected ? RunStyle.primaryText : RunStyle.surface,
                            in: RoundedRectangle(cornerRadius: Radius.card))
                .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(RunStyle.border))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func intensityGlyph(_ effort: Effort) -> some View {
        let count = effort == .light ? 1 : effort == .moderate ? 2 : 3
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(1...3, id: \.self) { bar in
                RoundedRectangle(cornerRadius: 2).fill(effort == .light ? RunStyle.walk : RunStyle.jog).opacity(bar <= count ? 1 : 0.2)
                    .frame(width: 7, height: CGFloat(10 + bar * 7))
            }
        }.frame(width: 30).accessibilityHidden(true)
    }

    private var sessionStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How did the session feel?").font(RunType.largeTitle)
            Text("Your answer fine-tunes your next session.").font(RunType.body)
                .foregroundStyle(RunStyle.isSignature ? RunStyle.secondaryText : RunStyle.primaryText)
            if draft.original.training?.plan?.isInterval == true {
                Text("The efforts are meant to feel hard. Choose Hard or Too much only if the session felt harder than that.")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
            SettingsGroup {
                ForEach(WorkoutFeeling.allCases) { feeling in
                    Button { save(feeling: feeling) } label: {
                        HStack {
                            Text(feeling.title).font(RunType.headline)
                            Spacer()
                            Image(systemName: "chevron.right").font(RunType.caption).accessibilityHidden(true)
                        }.foregroundStyle(RunStyle.primaryText).frame(minHeight: 56).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if feeling != WorkoutFeeling.allCases.last { Divider() }
                }
            }
            Button("Skip") { save(feeling: nil) }.buttonStyle(SecondaryButtonStyle())
            Text("Skipping counts as Just right.").font(RunType.footnote).foregroundStyle(.secondary)
        }
    }

    private func continueDistance() {
        if let message = draft.distanceValidation { validation = message; validationAttempt += 1 }
        else { advance() }
    }
    private func advance() { validation = nil; stepIndex += 1 }
    private func back() {
        if stepIndex == 0 { dismiss() }
        else { validation = nil; stepIndex -= 1 }
    }
    private func save(feeling: WorkoutFeeling?) {
        draft.feeling = feeling
        switch draft.save(in: store, endingSession: true) {
        case .success(let saved): receipt = saved
        case .failure(let failure): validation = failure.message; validationAttempt += 1
        }
    }
}
