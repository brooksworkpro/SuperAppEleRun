import SwiftUI

struct PlanScheduleRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let date: Date
    let scheduled: Bool
    let plan: TrainingPlan
    var doneToday = false
    private var today: Bool { Calendar.current.isDateInToday(date) }
    /// The date beside the session; above it at accessibility sizes, where it needs the width.
    private var row: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: scheduled ? .top : .center, spacing: 12))
    }

    var body: some View {
        Group {
            if scheduled { sessionCard } else { restRow }
        }.contentShape(Rectangle())
            .accessibilityElement(children: .ignore).accessibilityLabel(spokenLabel)
    }
    private var restRow: some View {
        HStack(spacing: 12) {
            row {
                dateColumn
                Text("Rest day").font(.subheadline).foregroundStyle(RunStyle.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            chevron
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                row { dateColumn; sessionHeading }
                chevron.padding(.top, 8)
            }
            SessionProfile(timeline: SessionTimeline(plan.phases)).frame(height: 28)
            if plan.adjustment == .symptoms {
                Text(plan.reason).font(.footnote).foregroundStyle(RunStyle.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(PlanPhasePresentation.summary(plan.phases)).font(.footnote)
                    .foregroundStyle(RunStyle.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.padding(16)
            .background {
                RunStyle.surface
                if today {
                    LinearGradient(stops: [.init(color: RunStyle.orange.opacity(0.14), location: 0),
                                           .init(color: .clear, location: 0.55)], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22)
                .strokeBorder(today ? RunStyle.accentText.opacity(0.35) : RunStyle.border, lineWidth: 1))
    }
    private var dateColumn: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            : AnyLayout(VStackLayout(spacing: 4))
        return layout {
            Text(date.formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption.weight(.semibold))
                .foregroundStyle(scheduled && today ? RunStyle.accentText : RunStyle.tertiaryText)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(date.formatted(.dateTime.day()))
                .font(scheduled ? .title2.bold() : .headline.weight(.semibold))
                .foregroundStyle(scheduled ? RunStyle.primaryText : RunStyle.tertiaryText)
        }.frame(width: typeSize.isAccessibilitySize ? nil : 44)
    }
    private var sessionHeading: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(WorkoutKind.displayName(plan.title)).font(.headline).foregroundStyle(RunStyle.primaryText)
                status.font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(plan.minutes)").font(.title3.weight(.semibold)).foregroundStyle(RunStyle.primaryText)
                Text("min").font(.footnote).foregroundStyle(RunStyle.secondaryText)
            }.fixedSize(horizontal: true, vertical: false)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var status: Text {
        guard today else { return Text("Preview") }
        if doneToday {
            var value = AttributedString("Today · Done")
            if let range = value.range(of: "Done") { value[range].foregroundColor = RunStyle.positiveText }
            return Text(value)
        }
        return Text("Today")
    }
    private var chevron: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(RunStyle.tertiaryText)
    }
    private var spokenLabel: String {
        let day = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        guard scheduled else { return "\(day), Rest day" }
        let title = WorkoutKind.displayName(plan.title).replacingOccurrences(of: "&", with: "and")
        let status = today ? "Today\(doneToday ? ", Done" : "")" : "Preview"
        let description = plan.adjustment == .symptoms ? plan.reason : PlanPhasePresentation.spokenSummary(plan.phases)
        return "\(status), \(day), \(title), \(plan.minutes) minutes. \(description)."
    }
}
