import SwiftUI

struct TipThankYouView: View {
    let tip: ConfirmedTip
    let firstName: String
    let claimMoment: () -> Bool
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var heartVisible = false
    @State private var pulse = false
    @State private var dotsRise = false
    @State private var finalState = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 36)
                moment
                VStack(spacing: 12) {
                    Text(firstName.isEmpty ? "Thank you." : "Thank you, \(firstName).")
                        .font(.largeTitle.bold()).foregroundStyle(RunStyle.primaryText)
                    Text("Your tip helps keep EleRun free for every step.")
                        .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                }.multilineTextAlignment(.center)
                Label("\(tip.name) · \(tip.price)", systemImage: "checkmark")
                    .font(RunType.footnote).foregroundStyle(RunStyle.positiveText)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(RunStyle.goal.opacity(0.12), in: Capsule())
                Spacer(minLength: 36)
                Button("Done", action: done).buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("tips.thankYou.done")
            }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
                .background(alignment: .top) { AmbientGlow() }
        }.scrollBounceBehavior(.basedOnSize).emberScreen()
            .accessibilityIdentifier("tips.thankYou")
            .task { animateMoment() }
    }
    private var moment: some View {
        ZStack {
            if !reduceMotion, !finalState {
                Circle().stroke(RunStyle.goal, lineWidth: 2).frame(width: 110, height: 110)
                    .scaleEffect(pulse ? 1.7 : 0.8).opacity(pulse ? 0 : 0.6)
                TipRisingDots().offset(y: dotsRise ? -60 : 25).opacity(dotsRise ? 0 : 1)
            }
            TipHeart().scaleEffect(reduceMotion || finalState || heartVisible ? 1 : 0.6)
                .opacity(reduceMotion || finalState || heartVisible ? 1 : 0)
        }.frame(height: 180).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
    private func animateMoment() {
        guard !appeared else { return }
        appeared = true
        guard claimMoment() else { finalState = true; return }
        AppHaptics.milestone()
        guard !reduceMotion else { finalState = true; return }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) { heartVisible = true }
        withAnimation(.easeOut(duration: 1).repeatCount(2, autoreverses: false)) { pulse = true }
        withAnimation(.easeOut(duration: 2.3)) { dotsRise = true }
    }
}

private struct TipRisingDots: View {
    var body: some View {
        Canvas { context, size in
            let colors = [RunStyle.orange, RunStyle.goal, RunStyle.warmUp, Color.white]
            for index in 0..<20 {
                let x = size.width * (0.15 + Double((index * 37) % 100) / 140)
                let y = size.height * (0.15 + Double((index * 23) % 100) / 140)
                let diameter = index.isMultiple(of: 3) ? 5.0 : 3.0
                let rect = CGRect(x: x, y: y, width: diameter, height: diameter)
                context.fill(Path(ellipseIn: rect), with: .color(colors[index % colors.count]))
            }
        }.accessibilityHidden(true)
    }
}
