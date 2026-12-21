import SwiftUI

struct WorkoutSummaryStats: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let workout: WorkoutRecord
    let units: RunUnits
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
                        .accessibilityIdentifier("workout.averageHeartRate")
                    MetricTile(title: "Max heart rate", value: "\(Int(maximum.rounded()))", unit: "bpm")
                        .accessibilityIdentifier("workout.maxHeartRate")
                }
            }
            if heartRate.hasFullCoverage {
                Text(heartRate.sourceCaption).font(RunType.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("workout.heartRateSource")
            }
        }.emberCard()
    }

    @ViewBuilder private var primaryTiles: some View {
            MetricTile(title: "Distance", value: distance, unit: workout.completedDistanceKM == nil ? "" : units.distanceSymbol)
                .accessibilityIdentifier("workout.completedDistance")
            MetricTile(title: "Active time", value: WorkoutRecord.clock(workout.seconds), unit: "min:sec")
            MetricTile(title: "Avg pace", reading: workout.pace(units: units))
            if let capture = workout.capture, capture.mode == .outdoor {
                MetricTile(title: "Elevation gain", reading: WorkoutElevation(capture: capture, forDisplay: true).ascent.map { units.elevation($0) } ?? "—")
                    .accessibilityIdentifier("workout.elevationGain")
            } else {
                MetricTile(title: "Activity minutes", value: "\(Int(workout.heartMinutes))", unit: "min")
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
            Text("\(capture.gaps) GPS gaps. Distance and elevation may be incomplete.")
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
    nonisolated var position: Double
    nonisolated var animatableData: Double {
        get { position }
        set { position = newValue }
    }
    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / ClimbTrail.shared.space[0]
            let point = ClimbTrail.shared.point(at: position)
            Circle().fill(.white).frame(width: 9, height: 9)
                .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1.5).frame(width: 17, height: 17))
                .shadow(color: .white, radius: 8)
                .position(x: point.x * scale, y: (point.y - FinishClimb.crop) * scale)
        }
    }
}

struct FinishClimb: View {
    let recap: TrainingRecap
    let mountain: MountainRange
    let time: ClimbTime
    static let crop: CGFloat = 244
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @State private var arrived = false
    @State private var ready = false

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
                    if ready {
                        FinishMarker(position: arrived || still || spoken ? finish : route.start)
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
            }.padding(Space.x16)
        }
        .background(RunStyle.surface).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout.climb")
        .task(id: ready) {
            guard ready else { return }
            guard !arrived, !still, !spoken else { arrived = true; return }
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
