import SwiftUI

/// Compatibility entry point; the shared bar only renders the supplied phases.
struct PlanTimeline: View {
    let phases: [WorkoutPhase]
    var height: CGFloat = 16
    var body: some View {
        IntervalBar(phases: phases, height: height)
    }
}
