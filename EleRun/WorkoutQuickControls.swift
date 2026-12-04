import SwiftUI

struct WorkoutQuickControls: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: ActiveSession

    private var voice: Binding<Bool> {
        Binding(get: { store.state.activeSession?.options?.voice ?? false },
                set: { store.setSessionVoice($0) })
    }
    private var autoPause: Binding<Bool> {
        Binding(get: { store.state.activeSession?.options?.autoPause ?? false },
                set: { store.setSessionAutoPause($0) })
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            switchCard("Voice", value: voice, identifier: "workout.voice")
            if session.options?.mode == .outdoor {
                switchCard("Auto-pause", value: autoPause, identifier: "workout.autoPause")
            }
        }
    }

    private func switchCard(_ title: String, value: Binding<Bool>, identifier: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text(title).font(.caption.weight(.semibold)).fixedSize()
                Spacer(minLength: 0)
                control(title, value: value, identifier: identifier)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline.weight(.semibold))
                control(title, value: value, identifier: identifier)
            }
        }
        .padding(12).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(RunStyle.hairline(scheme), lineWidth: 1))
    }

    private func control(_ title: String, value: Binding<Bool>, identifier: String) -> some View {
        Toggle(title, isOn: value.selectionFeedback())
            .toggleStyle(.switch).labelsHidden().tint(RunStyle.orange)
            .accessibilityLabel(title == "Auto-pause" ? "Automatic pause and resume" : "Voice coaching")
            .accessibilityAction { value.wrappedValue.toggle() }
            .accessibilityIdentifier(identifier)
    }
}
