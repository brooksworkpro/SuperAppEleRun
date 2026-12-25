import SwiftUI

extension EnvironmentValues {
    /// Scoped to redesigned screens; deferred screens opt out independently.
    @Entry var emberNight = false
}

struct EmberScreen: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .environment(\.emberNight, true)
            .foregroundStyle(RunStyle.primaryText, RunStyle.secondaryText, RunStyle.tertiaryText)
            .monospacedDigit()
            .tint(RunStyle.accentText)
            .background(RunStyle.canvas(scheme).ignoresSafeArea())
            .presentationBackground(RunStyle.canvas(scheme))
            .clearOfPadWindowButtons(.bottom)
    }
}
struct EmberList: ViewModifier {
    func body(content: Content) -> some View {
        content.listStyle(.insetGrouped).scrollContentBackground(.hidden).textCase(nil)
            .environment(\.defaultMinListRowHeight, 52).emberScreen()
    }
}

struct CanvasBarBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let canvas = RunStyle.canvas(scheme)
        VStack(spacing: 0) {
            LinearGradient(colors: [canvas.opacity(0), canvas], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
            canvas
        }
        .padding(.top, -24)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
    }
}
extension View {
    func emberScreen() -> some View { modifier(EmberScreen()) }
    func emberList() -> some View { modifier(EmberList()) }
    func emberCard(padding: CGFloat = Space.x20, accentTop: Bool = false) -> some View {
        modifier(EmberCard(padding: padding, accentTop: accentTop))
    }
    func emberSection() -> some View {
        listRowBackground(RunStyle.surface).listRowSeparatorTint(RunStyle.border)
    }
}

/// Side by side; one above the other at accessibility text sizes, where each part needs the width.
struct AdaptiveRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var alignment = VerticalAlignment.center
    var spacing = Space.x12
    @ViewBuilder let content: Content
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x8))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        // Its own height when stacked, so a spacer between the parts adds nothing.
        layout { content }.fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
    }
}

/// A label beside its value, or above it at accessibility text sizes. Lists already do this.
struct AdaptiveLabeledStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }
    private struct Row: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        let configuration: LabeledContentStyleConfiguration
        var body: some View {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.x4) { configuration.label; configuration.content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                LabeledContent(configuration).labeledContentStyle(.automatic)
            }
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(RunType.headline)
            .foregroundStyle(RunStyle.actionLabel)
            .padding(.horizontal, Space.x16).padding(.vertical, Space.x12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RunStyle.orange, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .shadow(color: enabled ? RunStyle.orange.opacity(0.35) : .clear, radius: 24, y: 8)
            .opacity(enabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .minimumTapTarget()
    }
}
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(RunStyle.primaryText)
            .padding(.horizontal, Space.x16).padding(.vertical, Space.x8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RunStyle.elevated, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
            .opacity(enabled ? 1 : 0.35).scaleEffect(configuration.isPressed ? 0.98 : 1)
            .minimumTapTarget()
    }
}
struct Chip: View {
    let title: String
    var symbol: String? = nil
    var selected = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: Space.x8) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(title)
        }.font(RunType.footnote).foregroundStyle(selected ? RunStyle.canvas(scheme) : RunStyle.primaryText)
            .padding(.horizontal, Space.x12).frame(minHeight: 36)
            .background(selected ? RunStyle.primaryText : RunStyle.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? .clear : RunStyle.hairline(scheme), lineWidth: 1))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct EmberCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding = Space.x20
    var fill: Color? = nil
    var accentTop = false
    func body(content: Content) -> some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(fill ?? RunStyle.surface)
                    .overlay {
                        if accentTop {
                            LinearGradient(stops: [.init(color: RunStyle.orange.opacity(0.12), location: 0),
                                                   .init(color: .clear, location: 0.4)], startPoint: .top, endPoint: .bottom)
                                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        }
                    }
            }
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
    }
}
struct SettingsGroup<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, Space.x16)
            .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
    }
}
struct SettingsRow: View {
    @Environment(\.emberNight) private var ember
    let title: String
    var detail: String? = nil
    let icon: String
    var chevron = false
    @ViewBuilder var body: some View {
        if ember { row }
        else { legacyRow }
    }
    private var row: some View {
        HStack(spacing: Space.x12) {
            Image(systemName: icon).font(RunType.body).foregroundStyle(RunStyle.primaryText)
                .dynamicTypeSize(...DynamicTypeSize.xLarge).frame(width: 30, height: 30)
                .background(RunStyle.elevated, in: RoundedRectangle(cornerRadius: Radius.icon, style: .continuous))
                .accessibilityHidden(true)
            Text(title).font(RunType.body).foregroundStyle(RunStyle.primaryText)
            Spacer(minLength: Space.x4)
            if let detail { Text(detail).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText) }
            if chevron {
                Image(systemName: "chevron.right").font(RunType.caption).foregroundStyle(RunStyle.tertiaryText)
                    .accessibilityHidden(true)
            }
        }.frame(minHeight: 52).padding(.vertical, Space.x4).contentShape(Rectangle())
    }
    private var legacyRow: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(.secondary)
                .frame(width: 32, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            if chevron { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }.frame(minHeight: 56).padding(.vertical, 6).contentShape(Rectangle())
    }
}

/// A view of supplied phases only. Progress is a normalized fraction of elapsed time.
struct IntervalBar: View {
    /// The easy jogs and walks of an interval session, here and on Today's trail.
    nonisolated static let easyOpacity = 0.45
    let phases: [WorkoutPhase]
    var height: CGFloat = 16
    var progress: Double? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var direction
    var body: some View {
        GeometryReader { geometry in
            let total = max(1, phases.reduce(0) { $0 + max(0, $1.seconds) })
            let width = max(0, geometry.size.width - CGFloat(max(0, phases.count - 1)) * 3)
            ZStack(alignment: .leading) {
                HStack(spacing: 3) {
                    ForEach(phases) { phase in
                        RoundedRectangle(cornerRadius: height / 4, style: .continuous)
                            .fill(color(phase).opacity(opacity(phase, total: total)))
                            .frame(width: width * max(0, phase.seconds) / total)
                    }
                }
                if let progress {
                    let fraction = min(1, max(0, progress.isFinite ? progress : 0))
                    let position = playhead(fraction, width: width, total: total)
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(RunStyle.primaryText)
                        .frame(width: 3, height: height + 4)
                        .background {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(RunStyle.canvas(scheme))
                                .frame(width: 7, height: height + 8)
                        }
                        .offset(x: direction == .rightToLeft ? -position : position)
                }
            }
        }.frame(height: height)
            .accessibilityElement(children: .ignore).accessibilityLabel("Workout phases")
            .accessibilityValue(phases.map { "\($0.title), \(WorkoutRecord.clock($0.seconds))" }.joined(separator: "; "))
    }
    private func color(_ phase: WorkoutPhase) -> Color {
        // In an interval session the easy parts are lighter, so the hard efforts stand out.
        let color = RunStyle.phase(phase.resolvedKind)
        let easy = !phase.isHard && (phase.resolvedKind == .jog || phase.resolvedKind == .walk)
        return easy && phases.contains(where: \.isHard) ? color.opacity(Self.easyOpacity) : color
    }
    private func opacity(_ phase: WorkoutPhase, total: Double) -> Double {
        guard let progress, let index = phases.firstIndex(where: { $0.id == phase.id }) else { return 1 }
        let start = phases.prefix(index).reduce(0) { $0 + max(0, $1.seconds) } / total
        return progress >= start ? 1 : RunOpacity.upcoming
    }
    private func playhead(_ fraction: Double, width: CGFloat, total: Double) -> CGFloat {
        let elapsed = fraction * total
        var preceding = 0.0
        var gaps = 0
        for phase in phases.dropLast() {
            preceding += max(0, phase.seconds)
            if elapsed >= preceding { gaps += 1 }
        }
        return min(max(0, width + CGFloat(max(0, phases.count - 1)) * 3 - 3), width * fraction + CGFloat(gaps) * 3)
    }
}
struct StatView: View {
    let value: String
    let unit: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: Space.x4) {
            NumberWithUnit(value: value, unit: unit)
            if !label.isEmpty { Text(label).font(RunType.footnote).foregroundStyle(RunStyle.secondaryText) }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(label), \(value) \(unit)")
    }
}
struct NumberWithUnit: View {
    let value: String
    var unit = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.x4) {
            Text(value).font(RunType.stat).monospacedDigit().foregroundStyle(RunStyle.primaryText).layoutPriority(1)
            if !unit.isEmpty { Text(unit).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText) }
        }.lineLimit(1).minimumScaleFactor(0.5) // “30:00 min:sec” never breaks across lines.
            .fixedSize(horizontal: false, vertical: true)
    }
}
struct HeroNumber: View {
    let value: String
    var unit = ""
    @ScaledMetric(relativeTo: .largeTitle) private var size = 72.0
    init(value: String, unit: String = "", size: Double = 72) {
        self.value = value
        self.unit = unit
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.x8) {
            Text(value).font(.system(size: size, weight: .thin)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
            if !unit.isEmpty { Text(unit).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText) }
        }.accessibilityElement(children: .combine)
    }
}
struct MeasurementNumberInput: View {
    let title: String
    @Binding var text: String
    let unit: String
    var error: String? = nil
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            Text(title).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: Space.x4) {
                TextField(title, text: $text).keyboardType(.numberPad)
                    .font(RunType.stat).monospacedDigit().accessibilityLabel(title)
                    .formFieldError(error, value: text)
                Text(unit).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            }.padding(.horizontal, Space.x12).frame(minHeight: 56)
                .background(RunStyle.elevated, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
        }
    }
}

struct GlassCircleButton: View {
    let symbol: String
    let accessibilityLabel: String
    let action: () -> Void
    @ViewBuilder var body: some View {
        if #available(iOS 26, *) {
            button.glassEffect(.regular.interactive(), in: .circle)
        } else {
            button.background(.ultraThinMaterial, in: Circle())
        }
    }
    private var button: some View {
        Button(action: action) {
            Image(systemName: symbol).font(RunType.headline).foregroundStyle(RunStyle.primaryText)
                .frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(accessibilityLabel)
    }
}
