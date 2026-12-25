import SwiftUI

/// Shared compact interval route. Projection and sampling happen only on cache misses.
struct TodayRouteThumbnail: View {
    let workout: WorkoutRecord
    var size: CGFloat = 64
    private var symbol: String {
        let walk = WorkoutKind.displayName(workout.title) == WorkoutKind.walk.rawValue
        // The treadmill figures came with iOS 18; before that they would show nothing.
        guard #available(iOS 18, *) else { return walk ? "figure.walk" : "figure.run" }
        return walk ? "figure.walk.treadmill" : "figure.run.treadmill"
    }
    var body: some View {
        let drawable = CGSize(width: max(0, size - 18), height: max(0, size - 18))
        let geometry = TodayRoutePathCache.shared.paths(workoutID: workout.id, capture: workout.capture, size: drawable)
        return ZStack {
            if !geometry.runs.isEmpty {
                LinearGradient(colors: [Color(hex: 0x1C2026), Color(hex: 0x121417)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Canvas { context, _ in
                    for run in geometry.runs {
                        context.stroke(run.path, with: .color(RunStyle.routePhase(run.kind)),
                                       style: StrokeStyle(lineWidth: run.kind == .jog ? 3.5 : 2.5,
                                                          lineCap: .round, lineJoin: .round))
                    }
                }.padding(9)
            } else {
                RunStyle.warmUp.opacity(0.18)
                Image(systemName: symbol).font(.title2).foregroundStyle(RunStyle.warmUpText)
            }
        }.frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
    }
}
