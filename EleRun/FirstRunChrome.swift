import SwiftUI

struct FirstRunPage<Content: View, Actions: View>: View {
    var ambientOpacity = 1.0
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions
    var body: some View {
        ScrollView {
            content.frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) { AmbientGlow().opacity(ambientOpacity) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actions.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 12)
                .frame(maxWidth: 608).frame(maxWidth: .infinity)
                .background { CanvasBarBackground() }
        }
        .emberScreen().toolbar(.hidden, for: .navigationBar)
    }
}

struct FirstRunTopBar: View {
    let step: Int
    let back: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filled = false
    var body: some View {
        HStack(spacing: 20) {
            FirstRunBackButton(action: back)
            HStack(spacing: 6) {
                ForEach(1...4, id: \.self) { segment in
                    Capsule().fill(RunStyle.elevated)
                        .overlay(alignment: .leading) {
                            Capsule().fill(RunStyle.orange)
                                .scaleEffect(x: segment < step || (segment == step && (filled || reduceMotion)) ? 1 : 0,
                                             y: 1, anchor: .leading)
                        }
                        .frame(height: 4)
                        .shadow(color: segment == step ? RunStyle.orange.opacity(0.55) : .clear, radius: 6)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Step \(step) of 4")
        }.padding(.bottom, 12)
            .onAppear { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { filled = true } }
    }
}

struct FirstRunBackButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left").font(.body.weight(.semibold))
                .foregroundStyle(RunStyle.primaryText).frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Back")
    }
}

struct FirstRunHeading: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(.body).foregroundStyle(RunStyle.secondaryText) }
        }.fixedSize(horizontal: false, vertical: true)
    }
}

struct FirstRunPill: View {
    let title: String
    var caption: String? = nil
    let selected: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var selection: Binding<Bool> {
        Binding(get: { selected }, set: { _ in action() }).selectionFeedback(haptic: true)
    }
    var body: some View {
        Button { selection.wrappedValue = true } label: {
            VStack(spacing: 6) {
                Text(title).font(.subheadline.weight(.semibold))
                if let caption { Text(caption).font(.caption) }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(selected ? Color.black : RunStyle.primaryText)
            .background(selected ? RunStyle.primaryText : RunStyle.elevated, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? .clear : RunStyle.border, lineWidth: 1))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: selected)
    }
}

struct FirstRunHealthButton: View {
    let title: String
    let busy: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "heart.fill").foregroundStyle(.pink).accessibilityHidden(true)
                Text(title).foregroundStyle(RunStyle.primaryText)
                if busy { ProgressView().tint(RunStyle.secondaryText) }
            }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                .frame(maxWidth: .infinity).emberCard(padding: 12)
        }.buttonStyle(.plain).disabled(busy)
    }
}
