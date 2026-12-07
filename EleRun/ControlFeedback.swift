import SwiftUI
import UIKit
import AudioToolbox

@MainActor
enum AppHaptics {
    private static let segmentImpact = UIImpactFeedbackGenerator(style: .heavy)
    private static let holdImpact = UIImpactFeedbackGenerator(style: .light)
    private static let launchImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let success = UINotificationFeedbackGenerator()

    private static var enabled: Bool {
        EleRunStore.shared.preferences.hapticsEnabled ?? true
    }

    static func launchBeat() {
        guard enabled, UIApplication.shared.applicationState == .active else { return }
        launchImpact.impactOccurred(intensity: 0.45)
    }

    static func holdStarted() {
        guard enabled, UIApplication.shared.applicationState == .active else { return }
        holdImpact.prepare()
        holdImpact.impactOccurred(intensity: 1)
        success.prepare()
    }

    static func holdSucceeded() {
        guard enabled, UIApplication.shared.applicationState == .active else { return }
        success.notificationOccurred(.success)
    }

    static func milestone() {
        guard enabled, UIApplication.shared.applicationState == .active else { return }
        success.notificationOccurred(.success)
    }

    static func rewardReveal() {
        guard enabled, UIApplication.shared.applicationState == .active else { return }
        holdImpact.impactOccurred(intensity: 0.6)
    }

    static func segment() {
        guard enabled else { return }
        if UIApplication.shared.applicationState == .active {
            segmentImpact.prepare()
            segmentImpact.impactOccurred(intensity: 1)
        } else {
            // iOS ultimately controls whether locked/background vibration is allowed.
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
        }
    }
}

/// Retain the existing native role, tint, sizing and pressed appearance without
/// adding feedback to ordinary button activations.
struct FeedbackButtonStyle<Base: PrimitiveButtonStyle>: PrimitiveButtonStyle {
    let base: Base
    @Environment(\.emberNight) private var ember
    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if ember, base is BorderedProminentButtonStyle {
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(PrimaryButtonStyle())
        } else if ember, base is BorderedButtonStyle {
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(SecondaryButtonStyle())
        } else {
            Button(role: configuration.role, action: configuration.trigger) {
                configuration.label.minimumTapTarget()
            }.buttonStyle(base)
        }
    }
}

extension PrimitiveButtonStyle where Self == FeedbackButtonStyle<DefaultButtonStyle> {
    static var feedbackAutomatic: Self { Self(base: .automatic) }
}
extension PrimitiveButtonStyle where Self == FeedbackButtonStyle<PlainButtonStyle> {
    static var feedbackPlain: Self { Self(base: .plain) }
}
extension PrimitiveButtonStyle where Self == FeedbackButtonStyle<BorderedButtonStyle> {
    static var feedbackBordered: Self { Self(base: .bordered) }
}
extension PrimitiveButtonStyle where Self == FeedbackButtonStyle<BorderedProminentButtonStyle> {
    static var feedbackProminent: Self { Self(base: .borderedProminent) }
}
extension PrimitiveButtonStyle where Self == FeedbackButtonStyle<BorderlessButtonStyle> {
    static var feedbackBorderless: Self { Self(base: .borderless) }
}

struct FeedbackToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: Binding(get: { configuration.isOn }, set: {
            guard configuration.isOn != $0 else { return }
            configuration.isOn = $0
        })) { configuration.label }
        .toggleStyle(.switch)
    }
}

/// First-run-only feedback; ordinary app controls retain their silent defaults.
@MainActor enum ControlFeedback {
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let selection = UISelectionFeedbackGenerator()
    private static var enabled: Bool {
        (EleRunStore.shared.preferences.hapticsEnabled ?? true)
            && UIApplication.shared.applicationState == .active
    }
    static func reading() {
        guard enabled else { return }
        softImpact.impactOccurred(intensity: 0.65)
    }
    static func selected() {
        guard enabled else { return }
        selection.selectionChanged()
    }
}

extension Binding where Value: Equatable {
    /// Unchanged values do nothing. Only first-run selections opt into feedback.
    @MainActor func selectionFeedback(haptic: Bool = false) -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { value in
            guard value != wrappedValue else { return }
            wrappedValue = value
            if haptic { ControlFeedback.selected() }
        })
    }
}
