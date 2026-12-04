import SwiftUI
import UIKit
import AudioToolbox

@MainActor
enum AppHaptics {
    private static let tap = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
    private static let segmentImpact = UIImpactFeedbackGenerator(style: .heavy)
    private static let holdImpact = UIImpactFeedbackGenerator(style: .light)
    private static let holdSuccess = UINotificationFeedbackGenerator()
    private static var lastFeedback = Date.distantPast

    static func control() {
        guard UIApplication.shared.applicationState == .active,
              Date.now.timeIntervalSince(lastFeedback) > 0.12 else { return }
        lastFeedback = .now
        tap.prepare()
        tap.impactOccurred(intensity: 1.0)
    }

    static func changedSelection() {
        guard UIApplication.shared.applicationState == .active,
              Date.now.timeIntervalSince(lastFeedback) > 0.12 else { return }
        lastFeedback = .now
        selection.prepare()
        selection.selectionChanged()
    }

    static func holdStarted() {
        guard UIApplication.shared.applicationState == .active else { return }
        lastFeedback = .now
        holdImpact.prepare()
        holdImpact.impactOccurred(intensity: 1)
        holdSuccess.prepare()
    }

    static func holdSucceeded() {
        guard UIApplication.shared.applicationState == .active else { return }
        lastFeedback = .now
        holdSuccess.notificationOccurred(.success)
    }

    static func segment() {
        lastFeedback = .now
        if UIApplication.shared.applicationState == .active {
            segmentImpact.prepare()
            segmentImpact.impactOccurred(intensity: 1)
        } else {
            // iOS ultimately controls whether locked/background vibration is allowed.
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
        }
    }
}

/// Wrap activation, not touches: disabled controls stay silent, scrolling does
/// not buzz, and VoiceOver/keyboard activation receives the same feedback.
/// The inner native style preserves role, tint, sizing and pressed appearance.
struct FeedbackButtonStyle<Base: PrimitiveButtonStyle>: PrimitiveButtonStyle {
    let base: Base
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            AppHaptics.control()
            configuration.trigger()
        } label: { configuration.label }
        .buttonStyle(base)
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
            AppHaptics.changedSelection()
            configuration.isOn = $0
        })) { configuration.label }
        .toggleStyle(.switch)
    }
}

extension Binding where Value: Equatable {
    /// Used on discrete user controls only; never on text input or live scrubbing.
    @MainActor func selectionFeedback() -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { value in
            guard value != wrappedValue else { return }
            AppHaptics.changedSelection()
            wrappedValue = value
        })
    }
}
