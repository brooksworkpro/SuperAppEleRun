import ActivityKit
import SwiftUI
import WidgetKit

@main
struct EleRunWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        EleRunLiveActivity()
    }
}

struct EleRunLiveActivity: Widget {
    private let orange = Color(red: 1, green: 0.353, blue: 0.122)
    private static let cornerRoom: CGFloat = 8
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutLockScreen(context: context)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "elerun://workout"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        SprintMark(height: 14)
                        Text("EleRun").foregroundStyle(orange)
                    }
                }
                // The running clock fills its space; without this it stands beside the phase name.
                // The padding keeps the last digit clear of the rounded corner.
                DynamicIslandExpandedRegion(.trailing) {
                    ActivityClock(state: context.state).font(.title3.monospacedDigit())
                        .multilineTextAlignment(.trailing).padding(.trailing, Self.cornerRoom)
                }
                DynamicIslandExpandedRegion(.center) { Text(context.isStale ? "Open EleRun for latest phase" : context.state.phase).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.distance).font(.subheadline.monospacedDigit())
                        Spacer()
                        WorkoutPauseButton(context: context)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.paused ? "pause.fill" : "figure.run").foregroundStyle(orange)
            } compactTrailing: {
                if #available(iOS 27, *) { RoomyClock(state: context.state) } else { CompactClock(state: context.state) }
            } minimal: {
                Image(systemName: context.state.paused ? "pause.fill" : "figure.run").foregroundStyle(orange)
            }
            .keylineTint(orange)
            .widgetURL(URL(string: "elerun://workout"))
        }
    }
}

private struct WorkoutLockScreen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let context: ActivityViewContext<WorkoutActivityAttributes>
    /// Large text puts the distance under the clock: "Indoor · manual distance" would cover it.
    private var numbers: AnyLayout {
        typeSize >= .xLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
    }
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    SprintMark(height: 11)
                    Text("ELERUN").font(.caption.bold()).foregroundStyle(.orange)
                }
                Text(context.isStale ? "Open EleRun for latest phase" : context.state.autoPaused ? "Auto-paused" : context.state.phase)
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                numbers {
                    ActivityClock(state: context.state).font(.title2.monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7)
                    // The running clock takes all the width it's offered, so the distance goes first.
                    Text(context.state.distance).font(.caption.monospacedDigit()).foregroundStyle(.gray)
                        .lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                }
            }
            Spacer(minLength: 0)
            WorkoutPauseButton(context: context)
        }.padding(18).foregroundStyle(.white)
    }
}

private struct ActivityClock: View {
    let state: WorkoutActivityAttributes.ContentState
    var body: some View {
        if state.paused {
            Text(state.pausedClock)
        } else {
            Text(timerInterval: state.clockStart...max(state.clockStart, state.clockEnd), countsDown: false)
        }
    }
}

private struct CompactClock: View {
    let state: WorkoutActivityAttributes.ContentState
    var body: some View {
        ActivityClock(state: state).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 60)
    }
}

/// iPhone Duo, landscape, and iPhone 18 Pro beside another activity have no room for a clock: it
/// would be cut off, so the running figure stands alone.
@available(iOS 27, *)
private struct RoomyClock: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var limited
    let state: WorkoutActivityAttributes.ContentState
    var body: some View {
        if !limited { CompactClock(state: state) }
    }
}

private struct WorkoutPauseButton: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>
    var body: some View {
        Button(intent: SetWorkoutPausedIntent(sessionID: context.attributes.sessionID, paused: !context.state.paused)) {
            Image(systemName: context.state.paused ? "play.fill" : "pause.fill")
                .font(.title3.bold()).frame(width: 48, height: 48)
        }.buttonStyle(.borderedProminent).tint(.orange)
            .accessibilityLabel(context.state.paused ? "Resume workout" : "Pause workout")
    }
}
