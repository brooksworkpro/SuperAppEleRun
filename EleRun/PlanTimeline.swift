import SwiftUI

/// A proportional view of the saved phases; it never changes the plan.
struct PlanTimeline: View {
    @Environment(\.colorScheme) private var scheme
    let phases: [WorkoutPhase]
    var height: CGFloat = 14

    var body: some View {
        GeometryReader { geometry in
            let total = max(1, phases.reduce(0) { $0 + $1.seconds })
            let gaps = CGFloat(max(0, phases.count - 1)) * 2
            let width = max(1, geometry.size.width - gaps)
            HStack(spacing: 2) {
                ForEach(phases) { phase in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(color(for: phase))
                        .frame(width: max(1, width * phase.seconds / total))
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Workout phases")
        .accessibilityValue(phases.map { "\($0.title), \(WorkoutRecord.clock($0.seconds))" }.joined(separator: "; "))
    }

    private func color(for phase: WorkoutPhase) -> Color {
        switch phase.resolvedKind {
        case .jog:
            return RunStyle.orange
        case .warmUp, .coolDown:
            return RunStyle.blue.opacity(scheme == .dark ? 0.35 : 0.28)
        case .walk:
            return RunStyle.blue.opacity(scheme == .dark ? 0.75 : 0.65)
        }
    }
}
