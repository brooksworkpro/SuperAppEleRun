import SwiftUI

/// The same interpolated endpoint drives the first-run marker and its whole-year label.
/// VoiceOver reads the gauge's final label, never this display-only count.
struct TravelingCardioAgeNumber: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(FitnessScience.ageLabel(value)).accessibilityHidden(true) }
}
