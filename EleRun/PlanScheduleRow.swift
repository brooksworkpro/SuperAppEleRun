import SwiftUI

struct PlanScheduleRow: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let date: Date
    let scheduled: Bool
    let plan: TrainingPlan
    private var today: Bool { Calendar.current.isDateInToday(date) }

    var body: some View {
        HStack(alignment: scheduled ? .top : .center, spacing: 16) {
            dateBadge
            VStack(alignment: .leading, spacing: scheduled ? 12 : 4) {
                if today { Eyebrow(text: "Today", color: RunStyle.secondaryText) }
                sessionHeading
                if scheduled {
                    PlanTimeline(phases: plan.phases, height: today ? 22 : 18)
                    Text(plan.reason).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(today ? nil : 2).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(RunStyle.tertiaryText).padding(.top, Space.x8).accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, scheduled ? 20 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(today ? RunStyle.elevated : .clear)
        .overlay(alignment: .leading) {
            if today {
                Capsule().fill(RunStyle.primaryText).frame(width: 3).padding(.vertical, Space.x16)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var dateBadge: some View {
        VStack(spacing: 6) {
            Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(.medium))
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(date.formatted(.dateTime.day())).font(scheduled ? .title2.weight(.semibold) : .body.weight(.medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(scheduled ? RunStyle.primaryText : RunStyle.secondaryText)
        .frame(width: 48).frame(minHeight: scheduled ? 64 : 40)
        .background(scheduled || today ? RunStyle.elevated : .clear, in: RoundedRectangle(cornerRadius: Radius.icon, style: .continuous))
    }

    private var sessionHeading: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(scheduled ? WorkoutKind.displayName(plan.title) : "Rest day")
                .font(scheduled ? today ? .title2.bold() : .title3.weight(.semibold) : .subheadline.weight(.medium))
                .foregroundStyle(scheduled ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if scheduled {
                NumberWithUnit(value: "\(plan.minutes)", unit: "min")
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}
