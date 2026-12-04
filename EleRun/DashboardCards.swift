import SwiftUI

struct CardioAgeCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
    @ScaledMetric(relativeTo: .largeTitle) private var ageSize = 120.0
    let action: () -> Void
    private var progress: FitnessProgress { store.fitnessProgress }
    private var progressColor: Color {
        if progress.atOwnAge { return RunStyle.green }
        return progress.improved ? RunStyle.blue : RunStyle.orange
    }
    private var ringColors: [Color] {
        [RunStyle.blue, RunStyle.blue.opacity(0.6), .white.opacity(0.7), progressColor.opacity(0.7),
         progressColor, progressColor.opacity(0.6), .white.opacity(0.5), RunStyle.blue]
    }
    var body: some View {
        Button(action: action) {
            ZStack {
                glow
                glassBody
                Circle().stroke(AngularGradient(colors: ringColors, center: .center, angle: .degrees(-30)), lineWidth: 3)
                    .padding(14)
                specular
                Circle().trim(from: 0, to: progress.fraction)
                    .stroke(progressColor.gradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(26)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: progress.fraction)
                    .accessibilityHidden(true)
                reading
            }.frame(maxWidth: 410).aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity).contentShape(Circle())
        }.buttonStyle(.feedbackPlain)
            .accessibilityLabel(store.cardioAge.map { "Estimated cardio age \(FitnessScience.ageLabel($0)). Age \(store.profile.age). \(store.fitnessSourceLabel). View fitness details." } ?? "Complete your profile for a cardio-age estimate.")
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { breathing = true }
            }
    }
    private var reading: some View {
        VStack(spacing: 6) {
            Text("CARDIO AGE").font(.caption.weight(.semibold)).tracking(2).foregroundStyle(.secondary)
            Text(store.cardioAge.map(FitnessScience.ageLabel) ?? "—")
                .font(.system(size: ageSize, weight: .light)).tracking(-6).lineLimit(1).minimumScaleFactor(0.5)
            Text("Real age \(store.profile.age)").font(.subheadline.weight(.medium))
                .foregroundStyle(progress.atOwnAge ? RunStyle.positive(scheme) : .secondary)
            Text(store.fitnessEstimateCaption).font(.caption2).foregroundStyle(.secondary)
        }.padding(38)
    }
    private var glassBody: some View {
        Circle().fill(RadialGradient(colors: scheme == .dark ? [Color(hex: 0x14161B), Color(hex: 0x07080A)] : [.white, Color(hex: 0xEEEEEA)],
                                    center: UnitPoint(x: 0.45, y: 0.4), startRadius: 0, endRadius: 210)).padding(14)
    }
    private var specular: some View {
        GeometryReader { geo in
            Ellipse().fill(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.1 : 0.5), .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: geo.size.width * 0.52, height: geo.size.height * 0.23)
                .position(x: geo.size.width / 2, y: geo.size.height * 0.25)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private var glow: some View {
        ZStack {
            Circle().stroke(AngularGradient(colors: ringColors, center: .center), lineWidth: breathing ? 16 : 12)
                .blur(radius: 19).opacity(scheme == .dark ? 0.22 : 0.10)
            Circle().stroke(AngularGradient(colors: ringColors, center: .center), lineWidth: 5).blur(radius: 5).opacity(0.2)
        }.padding(14).accessibilityHidden(true)
    }
}

struct HomeMetrics: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    private var weeklyDistance: String {
        let distances = store.workouts.filter { store.weekInterval.contains($0.date) }.compactMap(\.completedDistanceKM)
        return distances.isEmpty ? "—" : store.preferences.units.distance(distances.reduce(0, +))
    }
    var body: some View {
        let recovery = store.safetyHold ? nil : store.currentCheckIn?.recovery
        let count = typeSize.isAccessibilitySize ? 1 : recovery == nil ? 2 : 3
        let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: count)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
            MetricTile(title: "Distance this week", reading: weeklyDistance, compact: recovery != nil)
            MetricTile(title: "Last workout", value: store.workouts.first.map { WorkoutRecord.clock($0.seconds) } ?? "—",
                       unit: "min:sec", compact: recovery != nil)
            if let recovery {
                MetricTile(title: "Reported recovery", value: recovery, unit: "", compact: true)
            }
        }
        .padding(.vertical, 16)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }
}

struct WeekActivityCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    private var days: [Date] { store.weekActivityDays }
    private func minutes(on day: Date) -> Double { store.dayMinutes(day) }

    var body: some View {
        // State changes refresh immediately after a save; the timeline also keeps
        // the local day/week current when this screen stays open past midnight.
        TimelineView(.everyMinute) { _ in activityCard }
    }

    private var activityCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week").font(.title2.bold())
                Spacer(minLength: 8)
                Text("\(Int(store.weekMinutes)) / 150 min").font(.title3.weight(.semibold)).monospacedDigit()
            }
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(days, id: \.self) { day in dayBar(day) }
            }.padding(.top, 8)
            Text(store.weekMinutes >= 150 ? "150-minute guideline reached. Based on reported activity." : "Adult guideline: 150 min a week. Moderate counts once; vigorous twice; light adds none.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.runCard()
    }
    private func dayBar(_ day: Date) -> some View {
        let today = Calendar.current.isDateInToday(day)
        let minutes = minutes(on: day)
        let maximum = max(30, days.map { self.minutes(on: $0) }.max() ?? 0)
        return VStack(spacing: 10) {
            Text("\(Int(minutes))").font(.caption2.weight(.medium)).monospacedDigit()
                .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6).fill(RunStyle.raised(scheme))
                if minutes > 0 {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(today ? RunStyle.orange.gradient : RunStyle.positive(scheme).gradient)
                        .frame(height: max(4, 120 * min(minutes / maximum, 1)))
                }
            }.frame(height: 120)
            Text(day.formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(today ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(today ? Color.primary : .secondary)
                .frame(maxWidth: .infinity, minHeight: 26)
                .background(today ? RunStyle.raised(scheme) : .clear, in: Capsule())
        }.frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))), \(Int(minutes)) activity minutes\(today ? ", today" : "")")
    }
}
