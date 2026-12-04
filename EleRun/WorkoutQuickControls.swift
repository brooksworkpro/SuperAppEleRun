import SwiftUI

struct WorkoutQuickControls: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let session: ActiveSession

    private var voice: Binding<Bool> {
        Binding(get: { store.state.activeSession?.options?.voice ?? false },
                set: { store.setSessionVoice($0) })
    }
    private var paused: Binding<Bool> {
        Binding(get: { store.state.activeSession?.isPaused ?? true },
                set: { store.setSessionPaused($0, automatic: false) })
    }

    var body: some View {
        HStack(spacing: 12) {
            switchCard("Voice", symbol: session.options?.voice == true ? "speaker.wave.2" : "speaker.slash",
                       value: voice, identifier: "workout.voice")
            if session.elapsed(at: .now) < session.totalSeconds,
               !store.safetyHold || !session.isPaused {
                switchCard("Pause", symbol: "pause.circle", value: paused,
                           identifier: "workout.pause")
            }
        }
    }

    private func switchCard(_ title: String, symbol: String, value: Binding<Bool>,
                            identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
            HStack {
                Text(value.wrappedValue ? "On" : "Off")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Toggle(title, isOn: value.selectionFeedback())
                    .toggleStyle(.switch)
                    .labelsHidden().tint(RunStyle.orange)
                    .accessibilityLabel(title == "Pause" ? "Pause workout" : "Voice coaching")
                    .accessibilityAction { value.wrappedValue.toggle() }
                    .accessibilityIdentifier(identifier)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22)
            .strokeBorder(RunStyle.hairline(scheme), lineWidth: 0.5))
    }
}
