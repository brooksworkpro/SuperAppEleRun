import SwiftUI

struct CardioAgeCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
    let action: () -> Void
    private var improving: Bool { (store.cardioAge ?? 100) <= Double(store.profile.age) }
    private var ringColors: [Color] {
        [RunStyle.blue.opacity(0.2), RunStyle.blue, .white.opacity(scheme == .dark ? 0.75 : 0.2),
         improving ? RunStyle.green : RunStyle.orange, RunStyle.orange.opacity(0.4), RunStyle.blue.opacity(0.2)]
    }
    var body: some View {
        Button(action: action) {
            ZStack {
                glow
                Circle().stroke(AngularGradient(colors: ringColors, center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)), lineWidth: 2)
                    .padding(24)
                VStack(spacing: 8) {
                    Text("CARDIO AGE").font(.caption.weight(.semibold)).tracking(2).foregroundStyle(.secondary)
                    Text(store.cardioAge.map(FitnessScience.ageLabel) ?? "—")
                        .font(.system(size: 112, weight: .ultraLight)).tracking(-6).minimumScaleFactor(0.7)
                    Text("Real age \(store.profile.age)").font(.subheadline.weight(.medium)).foregroundStyle(RunStyle.positive(scheme))
                    Text(store.cardioAge == nil ? "Add your fitness result" : "Estimated · HUNT reference")
                        .font(.caption2).foregroundStyle(.secondary)
                }.padding(30)
            }.frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                .contentShape(Circle())
        }.buttonStyle(.plain)
            .accessibilityLabel(store.cardioAge.map { "Estimated cardio age \(FitnessScience.ageLabel($0)). Real age \(store.profile.age). View fitness results." } ?? "Add a fitness result for your cardio age estimate")
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { breathing = true }
            }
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
                Eyebrow(text: "Heart minutes this week")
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
            Text(store.weekMinutes >= 150 ? "Weekly target reached. Make time for recovery, too." : "150 moderate-equivalent minutes is the weekly goal. Vigorous minutes count double.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.runCard().accessibilityElement(children: .combine)
    }
}
