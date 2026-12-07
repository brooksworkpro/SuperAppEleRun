import SwiftUI

struct RunnerCollectionTile<Art: View>: View {
    let title: String
    let owned: Bool
    let selected: Bool
    let caption: String
    let action: () -> Void
    @ViewBuilder let art: () -> Art
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                art().frame(width: 64, height: 40).opacity(owned ? 1 : 0.35).accessibilityHidden(true)
                Text(title).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                    .foregroundStyle(owned ? RunStyle.primaryText : RunStyle.tertiaryText)
                Text(selected ? "Wearing" : owned ? "Ready" : caption)
                    .font(.caption).foregroundStyle(selected ? RunStyle.accentText : RunStyle.tertiaryText)
                    .multilineTextAlignment(.center)
            }.padding(.horizontal, 6).padding(.vertical, 12).frame(maxWidth: .infinity).frame(minHeight: 118)
                .background(RunStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    if selected { RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [RunStyle.orange.opacity(0.16), .clear], startPoint: .top, endPoint: .bottom)).allowsHitTesting(false) }
                }
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? RunStyle.accentText.opacity(0.75) : .white.opacity(0.08), lineWidth: selected ? 1.5 : 1))
        }.buttonStyle(.feedbackPlain)
            .accessibilityLabel("\(title), \(selected ? "wearing" : owned ? "ready" : "locked, " + caption)")
            .accessibilityHint(owned ? "Choose this piece" : "Preview and view requirements")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct RunnerCategoryChips<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { value in
                    Button { selection = value } label: {
                        Text(title(value)).font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 36)
                            .foregroundStyle(selection == value ? RunStyle.accentText : RunStyle.secondaryText)
                            .background(selection == value ? RunStyle.orange.opacity(0.16) : RunStyle.elevated, in: Capsule())
                            .overlay(Capsule().strokeBorder(selection == value ? RunStyle.accentText.opacity(0.5) : .white.opacity(0.1), lineWidth: 1))
                    }.buttonStyle(.feedbackPlain).accessibilityAddTraits(selection == value ? .isSelected : [])
                }
            }
        }
    }
}

extension RunnerUnlockPath {
    static func shortCaption(_ id: String) -> String {
        guard let step = step(id) else { return "Ready" }
        return "Step \(step.number) · \(step.activityDays) days"
    }
}
