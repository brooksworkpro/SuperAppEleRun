import SwiftUI

/// Presentation only: supplied ages are never recalculated or persisted here.
struct CardioAgeGauge: View {
    let cardioAge: Double?
    let realAge: Int
    var previousAge: Double? = nil
    var restingHeartRate: Double? = nil
    var isReveal = false
    var previousWasProfile = false
    var showsFinalState = false
    var travelsFromRealAge = false
    var onLanded: (() -> Void)? = nil
    @State private var landedMotionKey: String?
    @State private var numberPop = 0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 108.0
    @State private var arcAge: Double
    @State private var hasStartedSweep = false
    @State private var markerAge: Double
    @State private var historyOpacity = 0.0
    @State private var visible = false
    @State private var completedMotionKey: String?

    init(cardioAge: Double?, realAge: Int, previousAge: Double? = nil, restingHeartRate: Double? = nil,
         isReveal: Bool = false, previousWasProfile: Bool = false, showsFinalState: Bool = false,
         travelsFromRealAge: Bool = false, onLanded: (() -> Void)? = nil) {
        self.cardioAge = cardioAge
        self.realAge = realAge
        self.previousAge = previousAge
        self.restingHeartRate = restingHeartRate
        self.isReveal = isReveal
        self.previousWasProfile = previousWasProfile
        self.showsFinalState = showsFinalState
        self.travelsFromRealAge = travelsFromRealAge
        self.onLanded = onLanded
        // Seed the one-time reveal position before the first frame; later readings use motionKey.
        let current = cardioAge.flatMap { $0.isFinite ? $0 : nil }
        let previous = previousAge.flatMap { $0.isFinite ? $0 : nil }
        let finalArc = travelsFromRealAge ? current ?? Double(realAge) : max(Double(realAge), current ?? Double(realAge))
        _arcAge = State(initialValue: showsFinalState ? finalArc : Double(realAge))
        _markerAge = State(initialValue: travelsFromRealAge
            ? (showsFinalState ? current ?? Double(realAge) : Double(realAge))
            : previous ?? current?.rounded() ?? Double(realAge))
    }

    private var age: Double? { cardioAge.flatMap { $0.isFinite ? $0 : nil } }
    private var prior: Double? { previousAge.flatMap { $0.isFinite ? $0 : nil } }
    private var ageLabel: String { age.map(FitnessScience.ageLabel) ?? "—" }
    private var difference: Int { Int((age ?? Double(realAge)).rounded()) - realAge }
    private var years: String { "\(abs(difference)) \(abs(difference) == 1 ? "year" : "years")" }
    private var comparison: String {
        guard age != nil else { return "Complete your profile for an estimate" }
        if difference > 0 { return "\(years) above your age" }
        if difference < 0 { return "\(years) younger than your age" }
        return "Right at your age"
    }
    private var heartbeat: Double {
        guard let restingHeartRate, restingHeartRate.isFinite, restingHeartRate > 0 else { return 1 }
        return 60 / restingHeartRate
    }
    private var motionKey: String {
        "\(ageLabel)|\(prior.map(FitnessScience.ageLabel) ?? "—")|\(realAge)|\(reduceMotion)|\(showsFinalState)"
    }
    private var targetAge: Double? { age.map { isReveal ? $0 : $0.rounded() } }
    private var previousAnnouncement: String {
        guard isReveal, !travelsFromRealAge, let prior else { return "" }
        return " \(previousWasProfile ? "Profile estimate" : "Previous result") \(FitnessScience.ageLabel(prior))."
    }

    var body: some View {
        GeometryReader { geometry in
            dial(width: geometry.size.width)
        }
        .aspectRatio(1.25, contentMode: .fit).frame(maxWidth: 350)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(age == nil
            ? "Cardio age unavailable. You're \(realAge). Complete your profile for an estimate."
            : "Cardio age \(ageLabel). You're \(realAge). \(comparison).\(previousAnnouncement)")
        .task(id: motionKey) { await animateReading() }
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            if !isReveal { settleReading() }
        }
    }

    private func dial(width: CGFloat) -> some View {
        ZStack {
            dialTracks
            ticks(width: width)
            dialLabels(width: width)
            centerReading(width: width)
            markers(width: width)
        }.frame(width: width, height: width * 0.8)
            .accessibilityHidden(true)
    }

    private var dialTracks: some View {
        ZStack {
            GaugeArc(start: 25, end: 75).stroke(RunStyle.elevated, style: arcStroke(12))
            GaugeArc(start: 25, end: Double(realAge))
                .stroke(RunStyle.goal.opacity(0.45), style: arcStroke(12))
                .shadow(color: RunStyle.goal.opacity(0.35), radius: 8)
            if let age {
                if !travelsFromRealAge || age > Double(realAge) {
                    gapArc(to: travelsFromRealAge ? targetAge ?? age : max(Double(realAge), targetAge ?? age))
                }
                if let prior, !travelsFromRealAge, !isReveal || age < prior {
                    GaugeArc(start: prior, end: age)
                        .stroke(RunStyle.goal, style: arcStroke(4))
                        .opacity(reduceMotion ? 1 : historyOpacity)
                }
            }
        }
    }

    private func gapArc(to age: Double) -> some View {
        let end = reduceMotion ? age : arcAge
        let colors = age >= Double(realAge) ? RunStyle.gapColors : Array(RunStyle.gapColors.reversed())
        let gradient = AngularGradient(colors: colors, center: UnitPoint(x: 0.5, y: 0.625),
            startAngle: .degrees(GaugeGeometry.angle(min(Double(realAge), age))),
            endAngle: .degrees(GaugeGeometry.angle(max(Double(realAge), age))))
        return ZStack {
            GaugeArc(start: Double(realAge), end: end)
                .stroke(RunStyle.orange.opacity(0.45), style: arcStroke(16)).blur(radius: 9)
            GaugeArc(start: Double(realAge), end: end).stroke(gradient, style: arcStroke(12))
        }
    }

    private func ticks(width: CGFloat) -> some View {
        Path { path in
            for year in 25...75 {
                let length: CGFloat = year.isMultiple(of: 10) ? 12 : year.isMultiple(of: 5) ? 8 : 4
                path.move(to: GaugeGeometry.point(age: Double(year), width: width, radius: width * 0.4 + 10))
                path.addLine(to: GaugeGeometry.point(age: Double(year), width: width, radius: width * 0.4 + 10 + length))
            }
        }.stroke(RunStyle.tertiaryText, style: StrokeStyle(lineWidth: 1, lineCap: .round))
    }

    private func dialLabels(width: CGFloat) -> some View {
        ZStack {
            Text("You \(realAge)").font(.caption.weight(.semibold)).foregroundStyle(RunStyle.primaryText)
                .position(GaugeGeometry.point(age: Double(realAge), width: width, radius: width * 0.4 - 28))
            Text("Goal zone").font(.caption2.weight(.semibold)).foregroundStyle(RunStyle.positiveText)
                .position(GaugeGeometry.point(age: 30, width: width, radius: width * 0.4 - 30)
                    .applying(CGAffineTransform(translationX: 0, y: 14)))
            Text("25").position(x: width * 0.15, y: width * 0.765)
            Text("75+").position(x: width * 0.85, y: width * 0.765)
        }.font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
    }

    private func centerReading(width: CGFloat) -> some View {
        ZStack {
            Text(isReveal ? "Your cardio age" : "Cardio age").font(.footnote.weight(.semibold)).foregroundStyle(RunStyle.secondaryText)
                .position(x: width / 2, y: width * 0.31)
            heroReading(width: width)
                .position(x: width / 2, y: width * 0.485)
            if isReveal {
                Text("years").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                    .position(x: width / 2, y: width * 0.66)
                if let prior, !travelsFromRealAge {
                    Label("\(previousWasProfile ? "Estimate" : "Was") \(FitnessScience.ageLabel(prior))", systemImage: "circle")
                        .font(RunType.caption).foregroundStyle(RunStyle.accentText)
                        .position(x: width / 2, y: width * 0.77)
                }
            } else {
                comparisonText.font(RunType.footnote).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.65).frame(width: width * 0.94)
                    .position(x: width / 2, y: width * 0.68)
            }
        }.foregroundStyle(RunStyle.primaryText)
    }

    @ViewBuilder private func heroReading(width: CGFloat) -> some View {
        if travelsFromRealAge, age != nil {
            TravelingCardioAgeNumber(value: reduceMotion ? age ?? Double(realAge) : markerAge)
                .font(.system(size: min(heroSize, 136) * width / 350, weight: .thin)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5).frame(width: width * 0.52)
                .shadow(color: RunStyle.orange.opacity(0.35), radius: 20)
                .keyframeAnimator(initialValue: 1.0, trigger: numberPop) { content, scale in
                    content.scaleEffect(scale)
                } keyframes: { _ in
                    CubicKeyframe(1.07, duration: 0.18)
                    CubicKeyframe(1.0, duration: 0.32)
                }
        } else {
            Text(ageLabel).font(.system(size: heroSize * width / 350, weight: .thin)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5).frame(width: width * 0.52)
                .shadow(color: RunStyle.orange.opacity(0.35), radius: 20)
        }
    }

    private var comparisonText: Text {
        guard age != nil else { return Text(comparison).foregroundColor(RunStyle.secondaryText) }
        if difference == 0 { return Text(comparison).foregroundColor(RunStyle.positiveText) }
        let color = difference > 0 ? RunStyle.accentText : RunStyle.positiveText
        let suffix = difference > 0 ? " above your age" : " younger than your age"
        var value = AttributedString(years + suffix)
        if let range = value.range(of: years) { value[range].foregroundColor = color }
        return Text(value)
    }

    private func markers(width: CGFloat) -> some View {
        ZStack {
            Circle().fill(.white).frame(width: 14, height: 14)
                .overlay(Circle().stroke(RunStyle.canvas(scheme), lineWidth: 3))
                .position(GaugeGeometry.point(age: Double(realAge), width: width))
            if isReveal, !travelsFromRealAge, let prior {
                Circle().stroke(RunStyle.orange, lineWidth: 2).frame(width: 18, height: 18)
                    .background(RunStyle.surface, in: Circle())
                    .position(GaugeGeometry.point(age: prior, width: width))
            }
            if let age {
                ZStack {
                    cardioMarker.offset(x: width * 0.4)
                }.frame(width: width, height: width)
                    .rotationEffect(.degrees(GaugeGeometry.angle(reduceMotion ? age : markerAge)))
                    .position(x: width / 2, y: width / 2)
            }
        }
    }

    private var cardioMarker: some View {
        ZStack {
            if !reduceMotion, visible, scenePhase == .active, !(travelsFromRealAge && showsFinalState) {
                GaugeHeartbeat(period: heartbeat)
            }
            Circle().fill(RunStyle.orange).frame(width: 20, height: 20)
                .overlay(Circle().stroke(RunStyle.canvas(scheme), lineWidth: 3))
        }.frame(width: 20, height: 20)
    }

    private func arcStroke(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round) }

    @MainActor private func settleReading() {
        guard let targetAge else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            arcAge = travelsFromRealAge ? targetAge : max(Double(realAge), targetAge)
            markerAge = targetAge
            historyOpacity = 1
            completedMotionKey = motionKey
        }
    }

    @MainActor private func notifyLanded(key: String, pop: Bool) {
        guard landedMotionKey != key else { return }
        landedMotionKey = key
        if pop && !reduceMotion && !showsFinalState { numberPop += 1 }
        onLanded?()
    }

    @MainActor private func animateReading() async {
        let key = motionKey
        guard !Task.isCancelled, let targetAge else { return }
        if completedMotionKey == key { notifyLanded(key: key, pop: false); return }
        if reduceMotion || showsFinalState {
            settleReading(); hasStartedSweep = true
            notifyLanded(key: key, pop: false)
            return
        }
        let firstSweep = !hasStartedSweep || isReveal
        hasStartedSweep = true
        if firstSweep {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                arcAge = Double(realAge)
                markerAge = travelsFromRealAge ? Double(realAge) : prior ?? targetAge
                historyOpacity = 0
            }
        }
        do {
            if firstSweep {
                try await Task.sleep(for: .milliseconds(isReveal ? 400 : 40))
            }
            // Retarget animatable endpoints, never the sweep fraction. SwiftUI
            // continues from each endpoint's current presentation when interrupted.
            withAnimation(.easeOut(duration: 1.4)) {
                arcAge = travelsFromRealAge ? targetAge : max(Double(realAge), targetAge)
            }
            withAnimation(.easeOut(duration: travelsFromRealAge || prior == nil ? 1.4 : 1.6)) { markerAge = targetAge }
            if prior != nil && !travelsFromRealAge {
                try await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeOut(duration: 0.5)) { historyOpacity = 1 }
                try await Task.sleep(for: .seconds(0.5))
            } else {
                try await Task.sleep(for: .seconds(1.4))
            }
            try Task.checkCancellation()
            guard motionKey == key else { return }
            completedMotionKey = key
            notifyLanded(key: key, pop: travelsFromRealAge)
        } catch {
            // Leaving Today settles the reading; changed readings retarget on return.
            // Focused result reveals retain their original replay behavior.
        }
    }
}

enum GaugeGeometry {
    static func angle(_ age: Double) -> Double { -210 + (min(75, max(25, age)) - 25) * 4.8 }
    static func point(age: Double, width: CGFloat, radius: CGFloat? = nil) -> CGPoint {
        let radians = angle(age) * .pi / 180
        let distance = radius ?? width * 0.4
        return CGPoint(x: width / 2 + cos(radians) * distance, y: width / 2 + sin(radians) * distance)
    }
}

struct GaugeArc: Shape {
    var start: Double
    var end: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(start, end) }
        set { start = newValue.first; end = newValue.second }
    }
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let first = GaugeGeometry.angle(start), last = GaugeGeometry.angle(end)
        guard abs(last - first) > 0.001 else { return path }
        path.addArc(center: CGPoint(x: rect.width / 2, y: rect.width / 2), radius: rect.width * 0.4,
                    startAngle: .degrees(first), endAngle: .degrees(last), clockwise: last < first)
        return path
    }
}

private struct GaugeHeartbeat: View {
    let period: Double
    var body: some View {
        Circle().fill(RunStyle.orange)
            .phaseAnimator([false, true]) { circle, expanded in
                circle.scaleEffect(expanded ? 2.1 : 1).opacity(expanded ? 0 : 0.35)
            } animation: { expanded in
                expanded ? .easeOut(duration: period * 0.7) : .easeIn(duration: period * 0.3)
            }
    }
}
