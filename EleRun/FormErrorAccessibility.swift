import SwiftUI

/// Repeated Save attempts refocus even when the wording hasn't changed.
struct FormErrorMessage: View {
    let message: String
    let attempt: Int
    var font: Font = .caption
    @AccessibilityFocusState(for: .voiceOver) private var focused: Bool

    var body: some View {
        Text(message).font(font).foregroundStyle(.red)
            .id("form.validation")
            .accessibilityFocused($focused)
            .task(id: attempt) {
                focused = false
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                focused = true
            }
    }
}

private struct FormErrorScroll: ViewModifier {
    let attempt: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.task(id: attempt) {
                guard attempt > 0 else { return }
                do { try await Task.sleep(for: .milliseconds(30)) } catch { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                    proxy.scrollTo("form.validation", anchor: .center)
                }
            }
        }
    }
}

extension View {
    func scrollToFormError(attempt: Int) -> some View {
        modifier(FormErrorScroll(attempt: attempt))
    }

    @ViewBuilder func formFieldError(_ error: String?, value: String) -> some View {
        if let error {
            accessibilityValue("\(value). \(error)")
        } else { self }
    }

    func measurementSaveHint(invalid: Bool) -> some View {
        accessibilityHint(invalid ? "Fix the highlighted measurement to save." : "")
    }
}
