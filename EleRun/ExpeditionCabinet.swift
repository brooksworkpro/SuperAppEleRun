import SwiftUI

extension ExpeditionPeak {
    var lampColor: UInt32 {
        switch self {
        case .primrose: 0x59E7AD
        case .arthur: 0xFFA491
        case .scafell: 0xB59CFF
        case .wyddfa: 0x23E8E0
        case .nevis: 0xFFD99A
        case .fuji: 0xFF85DC
        case .kilimanjaro: 0xFFBB32
        case .everest: 0x80CAFF
        }
    }
}

struct ExpeditionRouteCard: View {
    let peak: ExpeditionPeak
    let progress: ExpeditionProgress
    let open: (UUID) -> Void
    @Environment(EleRunStore.self) private var store

    var body: some View {
        let stops = progress.at(peak)
        let next = stops.first { $0.crossing == nil }
        VStack(alignment: .leading, spacing: Space.x12) {
            Text("Camps on the way").font(RunType.headline)
            if let next, !store.state.isDemo {
                let amount = progress.remaining(to: next.target, units: store.preferences.units)
                Text("\(amount) to \(next.stage.name.lowercased())").font(RunType.title).foregroundStyle(RunStyle.accentText)
                Text(guidance(next.stage, measure: progress.measure)).font(RunType.subheadline).fixedSize(horizontal: false, vertical: true)
            } else if !store.state.isDemo {
                HStack(spacing: Space.x12) {
                    SummitMedal(peak: peak).frame(width: 68, height: 68)
                    Text("\(peak.name) medal and trail light unlocked").font(RunType.headline)
                }
            }
            ForEach(stops) { stop in
                if let id = stop.crossing?.id {
                    Button { open(id) } label: { row(stop) }.buttonStyle(.plain)
                } else {
                    // Text, not a disabled button: those are dimmed too far to read.
                    row(stop).accessibilityElement(children: .combine)
                }
            }
            Text(progress.measure == .time
                 ? "Each camp marks a quarter of this leg. Times add up across recorded workouts."
                 : "Each camp marks a quarter of this leg. Targets use your total saved elevation gain.")
                .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }.emberCard()
    }

    private func row(_ stop: ExpeditionStop) -> some View {
        let reached = stop.crossing != nil
        let target = progress.measure.format(stop.target, units: store.preferences.units)
        let date = stop.crossing.map { " · " + $0.date.formatted(date: .abbreviated, time: .omitted) } ?? ""
        return HStack(spacing: Space.x12) {
            Image(systemName: stop.stage.symbol).dynamicTypeSize(...DynamicTypeSize.xLarge)
                .foregroundStyle(reached ? RunStyle.positiveText : RunStyle.secondaryText)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(stop.stage.name).font(RunType.headline)
                    .foregroundStyle(reached ? RunStyle.primaryText : RunStyle.secondaryText)
                Text(target + date).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
            Spacer(minLength: 0)
            if reached { Image(systemName: "chevron.forward").font(.footnote) }
        }.contentShape(Rectangle()).frame(minHeight: 44)
    }

    private func guidance(_ stage: ExpeditionStop.Stage, measure: ExpeditionMeasure) -> String {
        if measure == .time {
            return switch stage {
            case .base: "Start with a walk or an easy jog. Every recorded minute counts, even on a treadmill."
            case .ridge: "Base camp is behind you. Walking breaks between jogs count too."
            case .high: "Halfway through this leg. Keep your usual routine and pick up here next time."
            case .summit: "One section left. Take as many workouts as you like to reach the summit."
            }
        }
        return switch stage {
        case .base: "Start with a familiar route. Even a short uphill section can add to this climb."
        case .ridge: "Base camp is behind you. Follow your usual intervals and let the hills add up."
        case .high: "Halfway through this leg. Compare the elevation on two of your recent routes."
        case .summit: "One section left. There’s no deadline or need to finish in a single outing."
        }
    }
}

private struct SummitMedal: View {
    let peak: ExpeditionPeak
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let color = Color(hex: peak.lampColor)
            ZStack {
                Circle().fill(LinearGradient(colors: [.white, color, color.opacity(0.3), color],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(Color(hex: 0x0B0B11)).padding(side * 0.04)
                ExpeditionScene(peak: peak, lamp: peak.lampColor, progress: 1)
                    .frame(width: side * 1.26, height: side * 0.86)
                    .frame(width: side * 0.86, height: side * 0.86).clipShape(Circle())
                Circle().strokeBorder(color.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
                    .padding(side * 0.067)
            }.frame(width: side, height: side)
        }.accessibilityHidden(true)
    }
}

struct ExpeditionCabinet: View {
    let measure: ExpeditionMeasure
    @Environment(EleRunStore.self) private var store
    @State private var workout: WorkoutRecord?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let progress = store.expedition(measure)
        let lamp = progress.equippedLamp(store.preferences.lamp(for: measure))
        ScrollView {
            VStack(alignment: .leading, spacing: Space.x16) {
                Text("Summit medals · " + measure.title).font(RunType.title)
                Text("Each virtual summit unlocks a light for your illustrated trail. Tap a medal to change the color.")
                    .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 230 : 130))], spacing: Space.x12) {
                    ForEach(ExpeditionPeak.allCases) { item in
                        let crossing = progress.reached[item]
                        Button { choose(item) } label: {
                            VStack(spacing: Space.x8) {
                                if crossing != nil {
                                    SummitMedal(peak: item).frame(width: 92, height: 92)
                                } else {
                                    Image(systemName: "lock.fill").font(.title2)
                                        .frame(width: 92, height: 92).background(RunStyle.elevated, in: Circle())
                                }
                                Text(item.name).font(RunType.headline)
                                Text(crossing?.date.formatted(date: .abbreviated, time: .omitted) ?? measure.label(item, units: store.preferences.units))
                                    .font(RunType.caption)
                                Label(lamp == item ? "In use" : crossing == nil ? "Locked" : "Use light",
                                      systemImage: lamp == item ? "checkmark.circle.fill" : "flashlight.on.fill")
                                    .font(RunType.footnote)
                                    .foregroundStyle(crossing == nil ? RunStyle.primaryText : Color(hex: item.lampColor))
                            }
                            .frame(maxWidth: .infinity).emberCard(padding: Space.x12, accentTop: lamp == item)
                        }.buttonStyle(.plain).disabled(crossing == nil)
                    }
                }
                if lamp != nil {
                    Button("Restore ember light") { choose(nil) }.buttonStyle(SecondaryButtonStyle())
                }
                NavigationLink { RunnerCustomizer() } label: {
                    Label("Equip your runner", systemImage: "figure.run")
                }.buttonStyle(SecondaryButtonStyle())
                RunnerUnlockProgress()
                Text("Expedition history").font(RunType.title)
                if progress.stops.first?.crossing == nil { Text("Your first camp will appear here.").font(RunType.subheadline) }
                ForEach(progress.stops.reversed().filter { $0.crossing != nil }) { stop in
                    if let crossing = stop.crossing {
                        Button { workout = store.state.workouts.first { $0.id == crossing.id } } label: {
                            HStack {
                                Image(systemName: stop.stage.symbol).foregroundStyle(Color(hex: stop.peak.lampColor))
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(stop.peak.name) · \(stop.stage.name)").font(RunType.headline)
                                    Text(crossing.date.formatted(date: .abbreviated, time: .omitted))
                                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                                }
                                Spacer()
                                Image(systemName: "chevron.forward").font(.footnote)
                            }.emberCard(padding: Space.x12)
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(Space.x20)
        }.emberScreen().navigationTitle("Expedition collection").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $workout) { WorkoutSummarySheet(workoutID: $0.id) }
    }
    private func choose(_ peak: ExpeditionPeak?) {
        guard !store.state.isDemo, peak == nil || store.expedition(measure).equippedLamp(peak?.id) != nil else { return }
        var preferences = store.preferences
        if measure == .time { preferences.timeLamp = peak?.id }
        else { preferences.expeditionLamp = peak?.id }
        store.setPreferences(preferences)
    }
}
