import SwiftUI

struct WorkoutSummaryStats: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let workout: WorkoutRecord
    let units: RunUnits
    var reveal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.scenePhase) private var phase
    @State private var visible = false
    private var immediate: Bool {
        !reveal || reduceMotion || spoken || phase != .active || ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private func appear(_ index: Int) -> some ViewModifier {
        StatArrival(show: immediate || visible, delay: Double(index) * 0.09, animate: !immediate)
    }

    private struct StatArrival: ViewModifier {
        let show: Bool
        let delay: Double
        let animate: Bool
        func body(content: Content) -> some View {
            content.opacity(show ? 1 : 0).offset(y: show ? 0 : 6)
                .animation(animate ? .easeOut(duration: 0.26).delay(delay) : nil, value: show)
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 16), count: typeSize.isAccessibilitySize ? 1 : 2)
    }
    var body: some View {
        let heartRate = WorkoutHeartRate(capture: workout.capture)
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
                primaryTiles
                if heartRate.hasFullCoverage, let average = heartRate.average, let maximum = heartRate.maximum {
                    MetricTile(title: "Avg heart rate", value: "\(Int(average.rounded()))", unit: "bpm")
                        .modifier(appear(4))
                        .accessibilityIdentifier("workout.averageHeartRate")
                    MetricTile(title: "Max heart rate", value: "\(Int(maximum.rounded()))", unit: "bpm")
                        .modifier(appear(5))
                        .accessibilityIdentifier("workout.maxHeartRate")
                }
            }
            if heartRate.hasFullCoverage {
                Text(heartRate.sourceCaption).font(RunType.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("workout.heartRateSource")
            }
        }.emberCard()
            .onAppear { visible = true }
    }

    @ViewBuilder private var primaryTiles: some View {
            MetricTile(title: "Distance", value: distance, unit: workout.completedDistanceKM == nil ? "" : units.distanceSymbol)
                .modifier(appear(0))
                .accessibilityIdentifier("workout.completedDistance")
            MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec")
                .modifier(appear(1))
            MetricTile(title: "Avg pace", reading: workout.pace(units: units))
                .modifier(appear(2))
            if let capture = workout.capture, capture.mode == .outdoor {
                MetricTile(title: "Elevation gain", reading: WorkoutElevation(capture: capture, forDisplay: true).ascent.map { units.elevation($0) } ?? "—")
                    .modifier(appear(3))
                    .accessibilityIdentifier("workout.elevationGain")
            } else {
                MetricTile(title: "Activity minutes", value: "\(Int(workout.heartMinutes))", unit: "min")
                    .modifier(appear(3))
            }
    }
    private var distance: String {
        guard let km = workout.completedDistanceKM else { return "—" }
        return units.distanceValue(km).formatted(.number.precision(.fractionLength(2)))
    }
}

struct WorkoutSummaryDetails: View {
    let workout: WorkoutRecord
    let units: RunUnits
    var healthConnected = false
    var checkingHeartRate = false
    var checkHeartRate: (() -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Details").font(RunType.headline)
            WorkoutClockTimes(workout: workout)
            if let capture = workout.capture { captureDetails(capture) }
            WorkoutHeartRateDetails(capture: workout.capture, healthConnected: healthConnected,
                isChecking: checkingHeartRate, checkAgain: checkHeartRate)
            if !workout.note.isEmpty {
                Divider()
                Text(workout.note).font(RunType.body)
            }
        }.font(RunType.subheadline).emberCard()
    }

    @ViewBuilder private func captureDetails(_ capture: WorkoutCapture) -> some View {
        if let kilometers = capture.recordedDistanceKM {
            LabeledContent("GPS distance", value: units.completedDistance(kilometers))
                .accessibilityIdentifier("workout.gpsDistance")
        }
        if capture.mode == .outdoor {
            LabeledContent("Elevation loss", value: WorkoutElevation(capture: capture, forDisplay: true).descent.map { units.elevation($0) } ?? "—")
                .accessibilityIdentifier("workout.elevationLoss")
        }
        if let terrain = workout.terrainEffortKM {
            LabeledContent("Hill effort", value: units.terrainEffort(terrain))
                .accessibilityIdentifier("workout.terrainEffort")
        }
        if capture.gaps > 0 {
            Text("\(capture.gaps) GPS \(capture.gaps == 1 ? "gap" : "gaps"). Distance and elevation may be incomplete.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }
    }
}

struct WorkoutActivityFact: View {
    @Environment(EleRunStore.self) private var store
    let workout: WorkoutRecord
    var body: some View {
        let fact = HealthFacts.fact(id: workout.id, minutes: workout.seconds / 60, age: store.profile.currentAge(at: .now))
        VStack(alignment: .leading, spacing: 12) {
            Text("Activity facts").font(RunType.headline)
            Label(fact.title, systemImage: "sparkles").font(RunType.headline).foregroundStyle(RunStyle.accentText)
            Text(fact.body).font(RunType.subheadline)
            Link(destination: fact.url) { Text("\(fact.source) ↗").minimumTapTarget() }.font(RunType.caption)
        }.emberCard()
    }
}

/// Interpolate along the authored switchbacks, in the same coordinates as the light.
private struct FinishMarker: View, Animatable {
    let start: Double
    let finish: Double
    nonisolated var progress: Double
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let trail = ClimbTrail.shared
        let position = start + (finish - start) * progress
        let point = trail.point(at: position)
        let landing = max(0, 1 - abs(progress - 0.88) / 0.12)
        return Canvas { context, size in
            let scale = size.width / trail.space[0]
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: 0, y: -FinishClimb.crop)
            // Let the tail fade out before the marker settles. All samples
            // stay within the athlete's actual recorded part of the path.
            let length = min(position - start, 0.072, (finish - position) * 3)
            if length > 0 {
                var last = point
                for index in 1...18 {
                    let fade = 1 - Double(index) / 18
                    let next = trail.point(at: position - length * (1 - fade))
                    var segment = Path()
                    segment.move(to: last)
                    segment.addLine(to: next)
                    context.stroke(segment, with: .color(.white.opacity(fade * 0.88)),
                                   style: StrokeStyle(lineWidth: 1 + 3 * fade, lineCap: .round))
                    last = next
                }
            }
            let radius = 24.0 + 12 * landing
            let glow = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            let halo = Gradient(colors: [.white.opacity(0.78), Color(hex: 0xFFBA65).opacity(0.55), .clear])
            context.fill(Path(ellipseIn: glow), with: .radialGradient(halo, center: point, startRadius: 0, endRadius: radius))
            let dot = CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)
            context.fill(Path(ellipseIn: dot), with: .color(.white))
            let inset = -5 - 4 * landing
            context.stroke(Path(ellipseIn: dot.insetBy(dx: inset, dy: inset)), with: .color(.white.opacity(0.9)), lineWidth: 1.5)
        }.clipped()
    }
}

struct FinishClimb: View {
    let recap: TrainingRecap
    let mountain: MountainRange
    let time: ClimbTime
    let highlight: ClimbHighlight?
    static let crop: CGFloat = 223
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.scenePhase) private var scenePhase
    @State private var savingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var arrived = false
    @State private var ready = false
    private var instant: Bool { still || spoken || savingPower || scenePhase != .active }

    var body: some View {
        let route = ClimbLighting.inProgress(recap.plan.phases, progress: recap.fraction).visible(above: 487)
        let finish = route.marker ?? route.start
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { geo in
                let width = geo.size.width
                let scale = width / ClimbTrail.shared.space[0]
                ZStack(alignment: .topLeading) {
                    ClimbScene(time: time, age: nil, mountain: mountain, lighting: withoutDot(route),
                               lift: Self.crop * scale, numberOpacity: 0, pictureWidth: width,
                               onReady: { ready = true })
                        .opacity(instant || ready ? 1 : 0.14)
                        .animation(instant ? nil : .easeOut(duration: 0.55), value: ready)
                    if ready {
                        FinishMarker(start: route.start, finish: finish, progress: arrived || instant ? 1 : 0)
                    }
                }
            }.aspectRatio(ClimbTrail.shared.space[0] / (487 - Self.crop), contentMode: .fit)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.x8) {
                HStack {
                    Text("Your climb").font(RunType.headline)
                    Spacer()
                    Text("\(Int((recap.fraction * 100).rounded(.down)))%").monospacedDigit()
                        .font(RunType.headline).foregroundStyle(RunStyle.accentText)
                }
                Text(recap.summary).font(RunType.subheadline)
                Text("\(WorkoutRecord.clock(recap.timeline.duration)) of \(WorkoutRecord.clock(recap.plan.totalSeconds)) recorded")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                if let highlight {
                    Divider().padding(.vertical, Space.x4)
                    Label(highlight.title, systemImage: highlight.symbol)
                        .font(RunType.headline).foregroundStyle(RunStyle.accentText)
                    Text(highlight.detail).font(RunType.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(Space.x16)
        }
        .background(RunStyle.surface).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout.climb")
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            savingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: ready && !instant) {
            guard ready, !arrived else { return }
            guard !instant else { arrived = true; return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 1.8)) { arrived = true }
        }
    }

    private func withoutDot(_ route: ClimbLighting) -> ClimbLighting {
        var light = route
        light.marker = nil
        return light
    }
}
