import SwiftUI

struct CardioAgeCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let action: () -> Void
    private var age: Double? { store.cardioAge }
    private var difference: Int { Int((Double(store.profile.age) - (age ?? Double(store.profile.age))).rounded()) }
    private var color: Color {
        guard age != nil else { return RunStyle.orange }
        return difference >= 0 ? RunStyle.green : RunStyle.orange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Eyebrow(text: "Your cardio age")
                Spacer()
                Button(action: action) {
                    Image(systemName: "info.circle").foregroundStyle(.secondary).frame(width: 44, height: 34)
                }.accessibilityLabel("Cardio age methodology and fitness results")
            }
            hero
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg").foregroundStyle(RunStyle.orange)
                Text("Fitness, not your finish time.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("View fitness", action: action).font(.caption.weight(.semibold))
            }.padding(.top, 8)
        }
        .runCard()
    }

    private var hero: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { ring; insight }
            VStack(spacing: 18) { ring; insight }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [RunStyle.orange.opacity(0.11), .clear], center: .center, startRadius: 10, endRadius: 85))
            Circle().stroke(.primary.opacity(0.09), style: StrokeStyle(lineWidth: 1, dash: [1, 6]))
            Circle().inset(by: 9).stroke(.primary.opacity(0.055), lineWidth: 10)
            Circle().inset(by: 9).trim(from: 0, to: progress)
                .stroke(AngularGradient(colors: [RunStyle.orange.opacity(0.4), RunStyle.orange, color], center: .center, startAngle: .zero, endAngle: .degrees(300)),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: RunStyle.orange.opacity(scheme == .dark ? 0.3 : 0.08), radius: 10)
            VStack(spacing: 0) {
                Text(age.map(FitnessScience.ageLabel) ?? "—")
                    .font(.system(size: 60, weight: .semibold, design: .rounded)).tracking(-3)
                Text("YEARS · EST.").font(.system(size: 9, weight: .medium, design: .monospaced))
                    .tracking(1.5).foregroundStyle(.secondary)
            }
        }
        .frame(width: 162, height: 162)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(age.map { "Estimated fitness age \(FitnessScience.ageLabel($0)) years. HUNT reference comparison." } ?? "No fitness age estimate yet")
    }
    private var progress: Double { age.map { max(0.08, min(1, (80 - $0) / 60)) } ?? 0.08 }

    private var insight: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Your actual age").font(.caption).foregroundStyle(.secondary)
                Text("\(store.profile.age)").font(.system(.title, design: .rounded, weight: .semibold))
            }
            if age != nil {
                Label("\(abs(difference)) years \(difference >= 0 ? "below" : "above")", systemImage: difference >= 0 ? "arrow.down.right" : "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(difference >= 0 ? RunStyle.positive(scheme) : RunStyle.orange)
                Text(difference >= 0 ? "Keep showing up.\nIt all adds up." : "Your next chapter\nstarts one step at a time.")
                    .font(.caption).foregroundStyle(.secondary).lineSpacing(3)
            } else {
                Button("Add a fitness result", action: action).font(.caption.weight(.semibold))
                Text("Your estimate starts\nwith your own data.").font(.caption).foregroundStyle(.secondary)
            }
        }.frame(minWidth: 115, alignment: .leading)
    }
}

struct WeekActivityCard: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    private var days: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: store.weekInterval.start) }
    }
    private var maxMinutes: Double { max(35, days.map { store.dayMinutes($0) }.max() ?? 35) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: "This week")
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(Int(store.weekMinutes))").font(.system(.title, design: .rounded, weight: .bold))
                        Text("/ 150").font(.subheadline).foregroundStyle(.secondary)
                        Text("heart min").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "heart.fill").foregroundStyle(RunStyle.orange).font(.title3)
                    .padding(11).background(RunStyle.orange.opacity(0.09), in: Circle())
            }
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(days, id: \.self) { date in dayBar(date) }
            }
            HStack(spacing: 5) {
                Circle().fill(RunStyle.positive(scheme)).frame(width: 5, height: 5)
                Text(store.weekMinutes >= 150 ? "Weekly target reached. Recovery counts, too." : "Every active minute is a step forward.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.runCard()
    }

    private func dayBar(_ date: Date) -> some View {
        let minutes = store.dayMinutes(date)
        let isToday = Calendar.current.isDateInToday(date)
        let activeColor = isToday ? RunStyle.orange : RunStyle.green
        return VStack(spacing: 7) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 5).fill(.primary.opacity(0.045))
                RoundedRectangle(cornerRadius: 5).fill(activeColor)
                    .frame(height: minutes > 0 ? max(5, 42 * minutes / maxMinutes) : 0)
            }.frame(height: 42)
            Text(date.formatted(.dateTime.weekday(.narrow)))
                .font(.system(.caption2, design: .monospaced, weight: isToday ? .bold : .regular))
                .foregroundStyle(isToday ? RunStyle.orange : .secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide))), \(Int(minutes)) heart minutes")
    }
}
