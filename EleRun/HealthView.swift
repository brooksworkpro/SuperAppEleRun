import SwiftUI

private enum HealthSheet: String, Identifiable {
    case fitness, measurements, report
    var id: String { rawValue }
}

struct HealthView: View {
    @Environment(EleRunStore.self) private var store
    @State private var sheet: HealthSheet?
    @State private var milestone: FitnessMilestone?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var profile = false
    @Environment(\.progressRequest) private var progressRequest

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x16) {
                    header
                    FitnessTrendCard(action: { sheet = .fitness }, profileAction: { profile = true },
                                     milestoneAction: { milestone = $0 })
                    PerformanceLink()
                    TrainingWindowCard(history: TrainingWindows(store.state.workouts, now: .now),
                                       units: store.preferences.units, sample: store.state.isDemo)
                    HeartMinutesChart()
                    vitals
                    checkInRow
                    reportRow
                }.padding(.horizontal, Space.x20).padding(.bottom, Space.x32)
                    .background(alignment: .top) { AmbientGlow() }
            }.emberScreen().toolbar(.hidden, for: .navigationBar)
                .navigationPage(item: $sheet) { sheetContent($0) }
                .navigationPage(item: $milestone) { CardioAgeReveal(milestone: $0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .sheet(isPresented: $profile) { ProfileEditor(startFresh: store.state.isDemo) }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
                .onChange(of: progressRequest?.wrappedValue) { _, _ in
                    sheet = nil
                    milestone = nil
                }
        }
    }

    private var header: some View {
        HStack(spacing: Space.x12) {
            Text("Progress").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if store.state.isDemo { Chip(title: "Sample data") }
            Spacer(minLength: 0)
        }.padding(.top, Space.x16).padding(.bottom, Space.x8)
    }

    private var vitals: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Body and vitals").font(RunType.headline).padding(.bottom, Space.x8)
            vital("Resting heart rate", detail: store.latestRestingHR > 0 ? "Latest entered reading" : "Add a resting reading",
                  value: store.latestRestingHR > 0 ? "\(store.latestRestingHR)" : "—", unit: "bpm")
            Divider().overlay(RunStyle.border)
            vital("Blood pressure", detail: store.bloodPressure == "—" ? "Add a cuff reading" : "Entered reading",
                  value: store.bloodPressure, unit: "mmHg")
            Divider().overlay(RunStyle.border)
            vital("Weight", detail: store.profile.weightKG > 0 ? "Profile measurement" : "Add your weight", value: weight.value, unit: weight.unit)
            Divider().overlay(RunStyle.border)
            vital("Waist-to-height", detail: ratio == "—" ? "Add waist and height" : "Waist as a percentage of height",
                  value: ratio, unit: "%")
        }.emberCard()
    }

    private var weight: (value: String, unit: String) {
        let unit = store.preferences.units == .imperial ? "lb" : "kg"
        guard store.profile.weightKG.isFinite, store.profile.weightKG > 0 else { return ("—", unit) }
        let parts = store.preferences.units.weight(store.profile.weightKG).split(separator: " ")
        return (parts.first.map(String.init) ?? "—", parts.last.map(String.init) ?? "")
    }
    private var ratio: String {
        guard store.profile.heightCM > 0, store.profile.waistInches > 0 else { return "—" }
        return String(format: "%.0f", store.profile.waistInches * 2.54 / store.profile.heightCM * 100)
    }
    private func vital(_ title: String, detail: String, value: String, unit: String) -> some View {
        Button { sheet = .measurements } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.x12) { vitalLabel(title, detail); Spacer(minLength: 4); vitalValue(value, unit) }
                VStack(alignment: .leading, spacing: Space.x8) { vitalLabel(title, detail); vitalValue(value, unit) }
            }.padding(.vertical, Space.x12).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func vitalLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Space.x4) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(RunStyle.primaryText)
            Text(detail).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
        }
    }
    private func vitalValue(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.x4) {
            Text(value).font(.title3.weight(.medium)).foregroundStyle(RunStyle.primaryText)
            Text(unit).font(RunType.caption).foregroundStyle(RunStyle.primaryText)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(RunStyle.secondaryText).padding(.leading, 4)
        }.fixedSize(horizontal: true, vertical: false)
    }

    private var checkInRow: some View {
        Button { requestCheckIn = true } label: {
            HStack(spacing: Space.x12) {
                tile(store.currentCheckIn == nil ? "circle" : "checkmark", color: store.currentCheckIn == nil ? RunStyle.secondaryText : RunStyle.goal)
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text("Weekly check-in").font(RunType.headline)
                    Text(store.currentCheckIn.map { "Done · felt \($0.overall ?? $0.energy) of 5" } ?? "How was your week?")
                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(RunStyle.secondaryText)
            }.emberCard()
        }.buttonStyle(.plain)
    }
    private var reportRow: some View {
        Button { sheet = .report } label: {
            HStack(spacing: Space.x12) {
                tile("doc.text", color: RunStyle.accentText)
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text("\(Date().formatted(.dateTime.month(.wide))) report").font(RunType.headline)
                    Text("A look back at your month").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(RunStyle.secondaryText)
            }.emberCard()
        }.buttonStyle(.plain)
    }
    private func tile(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol).font(.title3).foregroundStyle(color).frame(width: 44, height: 44)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.icon))
            .accessibilityHidden(true)
    }
    @ViewBuilder private func sheetContent(_ target: HealthSheet) -> some View {
        switch target {
        case .fitness: FitnessView()
        case .measurements: MeasurementsView()
        case .report: MonthlyReportView()
        }
    }
}

struct MonthlyReportView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    private var runs: [WorkoutRecord] {
        guard let month = Calendar.current.dateInterval(of: .month, for: Date()) else { return [] }
        return store.workouts.filter { month.contains($0.date) }
    }
    private var distanceKM: Double? {
        let distances = runs.compactMap(\.completedDistanceKM)
        return distances.isEmpty ? nil : distances.reduce(0, +)
    }
    var body: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                    Text("Your monthly activity").font(.largeTitle.bold())
                    Text(store.state.isDemo ? "Sample journey · this month's summary" : "Your logged activity this month").font(.subheadline).foregroundStyle(.secondary)
                    MetricTile(title: "Sessions", value: "\(runs.count)", unit: "workouts").runCard()
                    VStack(alignment: .leading, spacing: 12) {
                        MetricTile(title: "Activity minutes", value: "\(Int(runs.reduce(0) { $0 + $1.heartMinutes }))", unit: "min")
                        Text("Moderate + twice vigorous minutes").font(.caption).foregroundStyle(.secondary)
                    }.runCard()
                    let reading = WorkoutDistanceReading(kilometers: distanceKM, units: store.preferences.units)
                    VStack(alignment: .leading, spacing: 12) {
                        MetricTile(title: "Distance", value: reading.value, unit: reading.unit)
                        if let alternate = reading.alternate { Text(alternate).font(.caption).foregroundStyle(.secondary) }
                    }.runCard()
                    Text("Totals from your saved workouts this month.").font(.subheadline).foregroundStyle(.secondary)
                }.padding(24)
            }.background(RunStyle.canvas(scheme)).navigationTitle(Date().formatted(.dateTime.month(.wide)))
                .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        }
    }
}
