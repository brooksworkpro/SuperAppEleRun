import SwiftUI

struct CardioAgeCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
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
                Circle().stroke(AngularGradient(colors: ringColors, center: .center, angle: .degrees(-30)), lineWidth: 2.5)
                    .padding(24)
                specular
                Circle().trim(from: 0, to: progress.fraction)
                    .stroke(progressColor.gradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(34)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: progress.fraction)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("CARDIO AGE").font(.caption.weight(.semibold)).tracking(2).foregroundStyle(.secondary)
                    Text(store.cardioAge.map(FitnessScience.ageLabel) ?? "—")
                        .font(.system(size: 112, weight: .ultraLight)).tracking(-6).minimumScaleFactor(0.7)
                    Text("Real age \(store.profile.age)").font(.subheadline.weight(.medium))
                        .foregroundStyle(progress.atOwnAge ? RunStyle.positive(scheme) : .secondary)
                    Text(store.fitnessEstimateCaption)
                        .font(.caption2).foregroundStyle(.secondary)
                }.padding(30)
            }.frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                .contentShape(Circle())
        }.buttonStyle(.feedbackPlain)
            .accessibilityLabel(store.cardioAge.map { "Estimated cardio age \(FitnessScience.ageLabel($0)). Age \(store.profile.age). \(store.fitnessSourceLabel). View fitness details." } ?? "Complete your profile for a cardio age estimate. No VO₂max test is required.")
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { breathing = true }
            }
    }
    private var glassBody: some View {
        Circle().fill(RadialGradient(colors: scheme == .dark ? [Color(hex: 0x14161B), Color(hex: 0x07080A)] : [.white, Color(hex: 0xEEEEEA)],
                                    center: UnitPoint(x: 0.45, y: 0.4), startRadius: 0, endRadius: 210)).padding(24)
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
                .blur(radius: 19).opacity(scheme == .dark ? 0.28 : 0.12)
            Circle().stroke(AngularGradient(colors: ringColors, center: .center), lineWidth: 5).blur(radius: 5).opacity(0.25)
        }.padding(24).accessibilityHidden(true)
    }
}

struct WeekActivityCard: View {
    @Environment(EleRunStore.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .firstTextBaseline) {
                Eyebrow(text: "Activity minutes this week")
                Spacer(minLength: 8)
                (Text("\(Int(store.weekMinutes))").font(.title3.bold()) + Text(" / 150").font(.subheadline).foregroundColor(.secondary))
                    .monospacedDigit().fixedSize()
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.10))
                    Capsule().fill(RunStyle.orange.gradient)
                        .frame(width: geometry.size.width * min(store.weekMinutes / 300, 1))
                    Rectangle().fill(.secondary).frame(width: 2).offset(x: geometry.size.width / 2)
                }
            }.frame(height: 16)
            Text(store.weekMinutes >= 150 ? "150-minute guideline marker reached. This is reported activity, not a health assessment." : "The adult guideline starts at 150 minutes a week. Reported vigorous minutes count twice.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.runCard().accessibilityElement(children: .combine)
    }
}
