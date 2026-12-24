import MapKit
import SwiftUI

enum WorkoutRouteMode: String, CaseIterable, Identifiable {
    case intervals = "Intervals", pace = "Pace"
    var id: String { rawValue }
}

struct WorkoutRouteView: View {
    let capture: WorkoutCapture
    var interactive = false
    var mode: WorkoutRouteMode = .intervals
    var rounded = true
    private var analysis: RouteSpeedAnalysis { RouteSpeedAnalysis(points: capture.points, paceMode: mode == .pace) }

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: interactive ? .all : []) {
            ForEach(analysis.segments) { segment in
                MapPolyline(coordinates: segment.coordinates)
                    .stroke(color(segment), style: StrokeStyle(lineWidth: segment.jog ? 5 : 3, lineCap: .round))
            }
            if let first = capture.points.first {
                Marker("Start", systemImage: "flag", coordinate: first.coordinate).tint(RunStyle.secondaryText)
            }
            if let last = capture.points.last {
                Marker("Finish", systemImage: "flag.checkered", coordinate: last.coordinate).tint(RunStyle.secondaryText)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .safeAreaPadding(20)
        .clipShape(RoundedRectangle(cornerRadius: rounded ? RunStyle.cornerRadius : 0))
        .accessibilityLabel(mode == .intervals ? intervalDescription
            : "GPS pace route. Blue: slower. Gray: usual. Accent: faster. Dim gray: unavailable. Speeds are smoothed over 30 seconds and compared separately for jogs and walks. Gaps and pauses stay unconnected.")
    }

    private var intervalDescription: String {
        let kinds = Set(capture.points.map(\.routeKind))
        var parts = ["GPS route."]
        if kinds.contains(.jog) { parts.append("\(RunStyle.isSignature ? "Orange" : "Accent") thick lines: jogs.") }
        if RunStyle.isSignature {
            if kinds.contains(.walk) { parts.append("Teal thin lines: walks.") }
            if kinds.contains(.warmUp) || kinds.contains(.coolDown) {
                parts.append("Indigo thin lines: warm-up and cool-down.")
            }
        } else if kinds.contains(.walk) || kinds.contains(.warmUp) || kinds.contains(.coolDown) {
            parts.append("Slate thin lines: walk, warm-up and cool-down.")
        }
        parts.append("Gaps and pauses stay unconnected.")
        return parts.joined(separator: " ")
    }

    private func color(_ segment: RouteSpeedSegment) -> Color {
        mode == .pace ? segment.band.color : RunStyle.routePhase(segment.kind)
    }
}

struct WorkoutRouteScreen: View {
    @Environment(EleRunStore.self) private var store
    let capture: WorkoutCapture
    @State private var mode: WorkoutRouteMode = .intervals

    var body: some View {
        NavigationStack {
            WorkoutRouteView(capture: capture, interactive: true, mode: mode, rounded: false)
                .safeAreaInset(edge: .top) { modePicker.padding(.horizontal, 20).padding(.bottom, 12) }
                .safeAreaInset(edge: .bottom) { legend.padding(20).background { CanvasBarBackground() } }
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton() } }
                .toolbarBackground(.hidden, for: .navigationBar)
        }.emberScreen()
    }

    private var modePicker: some View {
        Picker("Route view", selection: $mode) {
            ForEach(WorkoutRouteMode.allCases) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).padding(8).background(.regularMaterial, in: Capsule())
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mode == .intervals {
                WorkoutIntervalLegend(points: capture.points)
                WorkoutIntervalPaceRows(paces: RouteIntervalPaces(capture: capture), units: store.preferences.units)
            } else {
                HStack(spacing: 20) {
                    ForEach([RouteSpeedBand.slower, .usual, .faster]) { band in
                        Label { Text(band.title) } icon: { Capsule().fill(band.color).frame(width: 20, height: 4) }
                    }
                }.font(RunType.footnote)
                Text("Smoothed over 30 seconds. Jogs and walks are each compared with your usual pace for that type.")
                    .font(RunType.footnote).foregroundStyle(.secondary)
            }
        }.emberCard()
    }
}

struct WorkoutIntervalLegend: View {
    let points: [RoutePoint]
    private var kinds: Set<PhaseKind> { Set(points.map(\.routeKind)) }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { items }
            VStack(alignment: .leading, spacing: 8) { items }
        }.font(RunType.footnote).foregroundStyle(RunStyle.primaryText)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // It sits on the map; larger would be wider than the screen.
    }
    @ViewBuilder private var items: some View {
        if kinds.contains(.jog) { entry("Jog", kind: .jog, width: 5) }
        if RunStyle.isSignature {
            if kinds.contains(.walk) { entry("Walk", kind: .walk, width: 3) }
            if kinds.contains(.warmUp) || kinds.contains(.coolDown) { entry("Warm-up/cool-down", kind: .warmUp, width: 3) }
        } else if kinds.contains(.walk) || kinds.contains(.warmUp) || kinds.contains(.coolDown) {
            entry("Walk, warm-up, cool-down", kind: .walk, width: 3)
        }
    }
    private func entry(_ title: String, kind: PhaseKind, width: CGFloat) -> some View {
        Label { Text(title).fixedSize() } icon: {
            Capsule().fill(RunStyle.routePhase(kind)).frame(width: 20, height: width)
        }
    }
}

struct WorkoutIntervalPaceRows: View {
    let paces: RouteIntervalPaces
    let units: RunUnits
    var body: some View {
        VStack(spacing: 12) {
            paceRow("Avg jog pace", value: paces.pace(jog: true, units: units), color: RunStyle.jog)
            paceRow("Avg walk pace", value: paces.pace(jog: false, units: units), color: RunStyle.walk)
        }.font(RunType.subheadline).monospacedDigit()
    }
    private func paceRow(_ title: String, value: String, color: Color) -> some View {
        LabeledContent {
            Text(value)
        } label: {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 6, height: 6).accessibilityHidden(true)
                Text(title)
            }
        }
    }
}

struct WorkoutSplitsCard: View {
    let capture: WorkoutCapture
    let units: RunUnits
    var body: some View {
        if units == .imperial, capture.routePointCount < 2, !capture.splits.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("GPS checkpoints").font(RunType.headline)
                ForEach(capture.splits) { split in
                    splitRow("\(units.distance(Double(split.id)))",
                             time: WorkoutRecord.clock(capture.splits.filter { $0.id <= split.id }.reduce(0) { $0 + $1.seconds }))
                }
                Text("Cumulative checkpoint times only. Mile splits aren’t available.")
                    .font(RunType.caption).foregroundStyle(.secondary)
            }.emberCard()
        } else {
            let splits = capture.displaySplits(units: units)
            if !splits.isEmpty { splitsCard(splits) }
        }
    }

    private func splitsCard(_ splits: [WorkoutSplit]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Splits").font(RunType.headline)
            HStack { Text(units.splitName); Spacer(); Text("Time") }
                .font(RunType.caption).foregroundStyle(.secondary)
            ForEach(splits) { split in splitRow("\(split.id)", time: WorkoutRecord.clock(split.seconds)) }
            Text("GPS \(units == .imperial ? "mile" : "kilometer") splits exclude pauses. Distance edits don’t change split times.")
                .font(RunType.caption).foregroundStyle(.secondary)
        }.emberCard()
    }

    private func splitRow(_ title: String, time: String) -> some View {
        HStack(spacing: 20) {
            Text(title).font(.body.weight(.semibold)).monospacedDigit()
                .foregroundStyle(.secondary).frame(minWidth: 36, alignment: .leading)
            Spacer(minLength: 8)
            Text(time).font(.title2.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing)
        }.frame(minHeight: 52).padding(.vertical, 4).accessibilityElement(children: .combine)
    }
}
