import SwiftUI

struct ExpeditionLink: View {
    struct Contribution {
        let id: UUID
        let amount: Double
    }
    var contribution: Contribution? = nil
    var measure: ExpeditionMeasure? = nil
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let progress = store.expedition(measure ?? store.preferredExpedition)
        let earned = contribution.map { progress.earned(by: $0.id) } ?? []
        let goal = progress.goal(store.preferences.expeditionGoal)
        let stop = contribution.flatMap { workout in
            progress.stops.last { $0.crossing?.id == workout.id }
        }
        let target = earned.last ?? stop?.peak ?? goal
        let lamp = progress.equippedLamp(store.preferences.lamp(for: progress.measure))?.lampColor ?? 0xFF7C34
        let units = store.preferences.units
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x12))
            : AnyLayout(HStackLayout(spacing: Space.x12))
        NavigationLink {
            MountainExpeditions(startingAt: target, initialMeasure: progress.measure)
        } label: {
            VStack(alignment: .leading, spacing: Space.x12) {
                if !earned.isEmpty {
                    ExpeditionReveal(peak: target, fraction: 1, lamp: lamp)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                }
                layout {
                    if earned.isEmpty && !size.isAccessibilitySize {
                        ExpeditionScene(peak: target, lamp: lamp, progress: progress.fraction(target))
                            .frame(width: 96).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: Space.x4) {
                        Text(progress.measure.title).font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                        if let contribution {
                            if earned.isEmpty {
                                if let stop {
                                    Label("\(stop.stage.name) · \(target.name)", systemImage: stop.stage.symbol)
                                        .font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                                }
                                Text("Added \(progress.measure.format(contribution.amount, units: units)) to your expedition")
                                    .font(RunType.headline)
                                Text(progress.next == nil ? "All virtual summits reached" :
                                        "\(progress.remaining(goal, units: units)) to \(goal.name)")
                                    .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                            } else {
                                Label(earned.count == 1 ? "Virtual summit reached" : "\(earned.count) virtual summits reached",
                                      systemImage: "flag.checkered").font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                                Text(earned.map(\.name).joined(separator: " · ")).font(RunType.headline)
                                Text("View your summit card").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                            }
                        } else {
                            Text("Mountain expeditions").font(RunType.headline)
                            Text(store.state.isDemo ? "Preview the summits" : target.name + " · " + progress.status(target, units: units))
                                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        }
                    }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    if !size.isAccessibilitySize {
                        Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(RunStyle.secondaryText)
                    }
                }
            }.emberCard(padding: Space.x16, accentTop: !earned.isEmpty).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(contribution == nil ? "expedition.open" : "expedition.finish")
    }
}

/// The artwork animates once per presentation. Redrawing the light never
/// changes a workout, calls the store or plays a second finish sound.
private struct ExpeditionReveal: View {
    let peak: ExpeditionPeak
    let fraction: Double
    let lamp: UInt32
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.scenePhase) private var phase
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var played = false
    private var instant: Bool { still || spoken || lowPower || phase != .active }

    var body: some View {
        ExpeditionScene(peak: peak, lamp: lamp, progress: played || instant ? fraction : 0)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .task(id: instant) {
                guard !played else { return }
                guard !instant, fraction > 0 else { played = true; return }
                do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                withAnimation(.easeInOut(duration: 0.65 + 0.95 * fraction)) { played = true }
            }
    }
}

struct MountainExpeditions: View {
    let startingAt: ExpeditionPeak
    let initialMeasure: ExpeditionMeasure
    @State private var selectedMeasure: ExpeditionMeasure?
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @State private var selection: ExpeditionPeak?
    @State private var sharing: ExpeditionPeak?
    @State private var savedRun: UUID?
    private var peak: ExpeditionPeak { selection ?? startingAt }
    private var units: RunUnits { store.preferences.units }

    var body: some View {
        let progress = store.expedition(selectedMeasure ?? initialMeasure)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x16) {
                    Picker("How to climb", selection: Binding(get: { progress.measure }, set: chooseRoute)) {
                        ForEach(ExpeditionMeasure.allCases, id: \.self) { item in
                            Text(item.title).tag(item)
                        }
                    }.pickerStyle(.segmented).accessibilityIdentifier("expedition.measure")
                        .id("expedition.art")
                    ExpeditionHero(peak: peak, progress: progress, units: units, preview: store.state.isDemo)
                        .id(progress.measure)
                    if !store.state.isDemo, progress.reached[peak] == nil {
                        if store.preferences.expeditionGoal == peak.id, store.preferredExpedition == progress.measure {
                            Button("Use automatic summit selection") {
                                follow(nil, on: progress.measure)
                            }.buttonStyle(SecondaryButtonStyle())
                        } else {
                            Button { follow(peak, on: progress.measure) } label: {
                                Label("Follow " + peak.name, systemImage: "flag.fill")
                            }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("expedition.follow")
                        }
                    }
                    if !store.state.isDemo, let crossing = progress.reached[peak] {
                        Button { sharing = peak } label: {
                            Label("Share summit card", systemImage: "square.and.arrow.up")
                        }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("expedition.share")
                        Button { savedRun = crossing.id } label: {
                            Label("View the workout that reached this summit", systemImage: "figure.run")
                        }.buttonStyle(SecondaryButtonStyle())
                    }
                    ExpeditionRouteCard(peak: peak, progress: progress) { savedRun = $0 }
                    if !store.state.isDemo {
                        NavigationLink {
                            ExpeditionCabinet(measure: progress.measure)
                        } label: {
                            Label("Medals, gear and history", systemImage: "medal.fill")
                        }.buttonStyle(SecondaryButtonStyle())
                    }
                    VStack(alignment: .leading, spacing: Space.x12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Summits").font(RunType.headline).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Text(store.state.isDemo ? "Preview" : "\(progress.reached.count) of \(ExpeditionPeak.allCases.count)")
                                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        }
                        ForEach(ExpeditionPeak.allCases) { item in
                            Button {
                                selection = item
                                let motion = !still && !spoken && !ProcessInfo.processInfo.isLowPowerModeEnabled
                                withAnimation(motion ? .easeInOut(duration: 0.25) : nil) {
                                    proxy.scrollTo("expedition.art", anchor: .top)
                                }
                            } label: { summitRow(item, progress: progress) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(peak == item ? .isSelected : [])
                            .accessibilityHint("See this summit and your progress")
                            if item != .everest { Divider() }
                        }
                    }.emberCard()
                    VStack(alignment: .leading, spacing: Space.x8) {
                        Text("How the climb works").font(RunType.headline)
                        if progress.measure == .time {
                            Text("Walk or run indoors, on a treadmill or outside. Your active time adds up across recorded workouts. Pauses and manual entries don’t count.")
                            Text("A shorter edit reduces your time here. Extending a workout cannot add time beyond the recording.")
                        } else {
                            Text("Your saved elevation gain adds up across outdoor walks and runs. Each virtual summit matches the peak’s height above sea level.")
                            Text("GPS must cover at least 80% of the route with elevation readings, have no signal gaps and match the saved distance within 10%.")
                        }
                        Text("Each route has its own medals and trail lights. Follow any summit and collect the ones along the way. Changing or deleting workouts can change your progress.")
                    }.font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }.padding(Space.x20)
            }
        }
        .emberScreen()
        .navigationTitle("Mountain expeditions").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $sharing) { item in
            if !store.state.isDemo, progress.reached[item] != nil {
                ExpeditionShareSheet(peak: item, units: units, measure: progress.measure)
            }
        }
        .sheet(isPresented: Binding(get: { savedRun != nil }, set: { if !$0 { savedRun = nil } })) {
            if let savedRun { WorkoutSummarySheet(workoutID: savedRun) }
        }
    }

    private func chooseRoute(_ measure: ExpeditionMeasure) {
        selectedMeasure = measure
        selection = store.expedition(measure).goal(store.preferences.expeditionGoal)
        guard !store.state.isDemo else { return }
        var preferences = store.preferences
        preferences.expeditionMeasure = measure
        store.setPreferences(preferences)
    }

    private func follow(_ item: ExpeditionPeak?, on measure: ExpeditionMeasure) {
        guard !store.state.isDemo else { return }
        var preferences = store.preferences
        preferences.expeditionGoal = item?.id
        preferences.expeditionMeasure = measure
        store.setPreferences(preferences)
        selection = store.expedition(measure).goal(item?.id)
    }

    private func summitRow(_ item: ExpeditionPeak, progress: ExpeditionProgress) -> some View {
        let crossed = progress.reached[item]
        let goal = progress.goal(store.preferences.expeditionGoal)
        return HStack(spacing: Space.x12) {
            Image(systemName: crossed != nil ? "checkmark.circle.fill" : item == goal ? "flag.fill" : "circle")
                .font(.title3).foregroundStyle(crossed != nil ? RunStyle.positiveText : RunStyle.accentText)
                .dynamicTypeSize(...DynamicTypeSize.xLarge).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.x4) {
                Text(item.name).font(RunType.headline)
                let caption = crossed.map { "Reached " + $0.date.formatted(date: .abbreviated, time: .omitted) }
                let detail = caption ?? (!store.state.isDemo && goal == item ? "Your goal" : item.location)
                Text("\(progress.measure.label(item, units: units)) · \(detail)").font(RunType.footnote)
                    .foregroundStyle(RunStyle.secondaryText)
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: peak == item ? "chevron.up.circle.fill" : "chevron.forward")
                .font(.footnote.bold()).foregroundStyle(peak == item ? RunStyle.accentText : RunStyle.secondaryText)
                .accessibilityHidden(true)
        }.frame(minHeight: 48).contentShape(Rectangle())
    }
}

struct ExpeditionHero: View {
    let peak: ExpeditionPeak
    let progress: ExpeditionProgress
    let units: RunUnits
    let preview: Bool
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let amount = progress.fraction(peak)
        let crossed = progress.reached[peak]
        VStack(alignment: .leading, spacing: 0) {
            ExpeditionReveal(peak: peak, fraction: amount,
                lamp: progress.equippedLamp(store.preferences.lamp(for: progress.measure))?.lampColor ?? 0xFF7C34).id(peak)
            VStack(alignment: .leading, spacing: Space.x12) {
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text(preview ? "Preview" : crossed == nil ? "Virtual summit" : "Virtual summit reached")
                        .font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                    Text(peak.name).font(RunType.title).accessibilityAddTraits(.isHeader)
                    Text("\(peak.location) · \(progress.measure.achievement(peak, units: units))").font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                }
                if preview {
                    Text("Start your own journey to collect virtual summits.").font(RunType.subheadline)
                } else {
                    Divider()
                    let layout = size.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.x8))
                    layout {
                        Text("\(progress.measure.title) · \(progress.displayedGain(for: peak, units: units))")
                            .font(RunType.headline).frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(Int((amount * 100).rounded(.down)))%")
                            .font(RunType.headline).foregroundStyle(RunStyle.accentText)
                    }
                    ProgressView(value: amount).tint(RunStyle.orange).accessibilityHidden(true)
                    if let crossed {
                        Text("Reached \(crossed.date.formatted(date: .abbreviated, time: .omitted)) in \(crossed.workouts) \(crossed.workouts == 1 ? "workout" : "workouts").")
                            .font(RunType.subheadline)
                    } else {
                        Text("\(progress.remaining(peak, units: units)) to go · \(progress.climbs) \(progress.climbs == 1 ? "workout" : "workouts")")
                            .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                    }
                }
            }.padding(Space.x20)
        }
        .background(RunStyle.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(RunStyle.border))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("expedition.hero")
    }
}
