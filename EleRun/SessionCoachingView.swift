import SwiftUI

struct SessionCoachingNote: View {
    let coaching: SessionCoaching
    var nextLabel = "This plan"

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            Text(coaching.reason)
                .font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
            if let cue = coaching.effortCue {
                Text("During hard efforts").font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                Text(cue).font(RunType.subheadline)
            }
            if let change = coaching.change {
                comparison(change)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func comparison(_ change: SessionCoaching.Change) -> some View {
        let scale = max(change.before, change.after)
        return VStack(alignment: .leading, spacing: Space.x8) {
            let delta = Duration.seconds(abs(change.difference)).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))
            Text("\(change.metric.rawValue) · \(change.difference > 0 ? "+" : "−")\(delta)")
                .font(RunType.headline)
            measure("Last plan", seconds: change.before, scale: scale, color: RunStyle.secondaryText)
            measure(nextLabel, seconds: change.after, scale: scale, color: RunStyle.orange)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(change.metric.rawValue)
            .accessibilityValue("Last plan, \(spoken(change.before)). \(nextLabel), \(spoken(change.after)).")
    }

    private func measure(_ title: String, seconds: Double, scale: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.x4) {
            LabeledContent {
                Text(WorkoutRecord.clock(seconds.rounded())).monospacedDigit().foregroundStyle(RunStyle.primaryText)
            } label: {
                Text(title).foregroundStyle(RunStyle.secondaryText)
            }.font(RunType.footnote)
            GeometryReader { proxy in
                Capsule().fill(RunStyle.border)
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: proxy.size.width * (seconds / scale))
                    }
            }.frame(height: 5)
        }
    }

    private func spoken(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded()).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}

struct NextSessionCard: View {
    let preview: NextSessionPreview
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x12) {
            let date = preview.day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
            ViewThatFits(in: .horizontal) {
                Label("Up next · \(date)", systemImage: "calendar").fixedSize()
                VStack(alignment: .leading, spacing: Space.x4) {
                    Label("Up next", systemImage: "calendar")
                    Text(date)
                }
            }.font(RunType.footnote).foregroundStyle(RunStyle.accentText)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                Text("\(preview.day.name) · \(preview.day.minutes) min").fixedSize()
                VStack(alignment: .leading, spacing: Space.x4) {
                    Text(preview.day.name)
                    Text("\(preview.day.minutes) min").font(RunType.headline)
                }
            }.font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            if preview.day.checkDue {
                Label("A fitness check is due by then.", systemImage: "heart.text.square")
                    .fixedSize(horizontal: false, vertical: true)
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
            SessionCoachingNote(coaching: preview.coaching, nextLabel: "Next plan")
            Divider()
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack {
                    Text(expanded ? "Hide preview" : "Preview next session")
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").accessibilityHidden(true)
                }.font(RunType.headline).foregroundStyle(RunStyle.accentText)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("workout.previewNext")
            if expanded {
                SessionPreview(phases: preview.plan.phases)
                Text("Your plan may change after your next workout or check-in.")
                    .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
            }
        }.fixedSize(horizontal: false, vertical: true).emberCard(accentTop: true)
    }
}
