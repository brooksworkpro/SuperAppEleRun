import SwiftUI

struct PlanScheduleRow: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let date: Date
    let scheduled: Bool
    let plan: TrainingPlan
    private var today: Bool { Calendar.current.isDateInToday(date) }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            dateBadge
            VStack(alignment: .leading, spacing: 10) {
                if today { Eyebrow(text: "Today", color: RunStyle.orange) }
                sessionHeading
                if scheduled {
                    PlanTimeline(phases: plan.phases)
                    Text(plan.reason).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(today ? nil : 2).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(.secondary).padding(.top, 8).accessibilityHidden(true)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(today ? RunStyle.orange.opacity(scheme == .dark ? 0.08 : 0.04) : .clear)
        .overlay(alignment: .leading) {
            if today {
                Capsule().fill(RunStyle.orange).frame(width: 3).padding(.vertical, 16)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var dateBadge: some View {
        VStack(spacing: 6) {
            Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(.medium))
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(date.formatted(.dateTime.day())).font(.title2.weight(.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(today ? RunStyle.orange : scheduled ? Color.primary : Color.secondary)
        .frame(width: 48).frame(minHeight: 64)
        .background(scheduled || today ? RunStyle.raised(scheme) : .clear, in: RoundedRectangle(cornerRadius: 14))
    }

    private var sessionHeading: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(scheduled ? plan.title : "Rest day")
                .font(scheduled ? .headline : .subheadline.weight(.medium))
                .foregroundStyle(scheduled ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if scheduled {
                Text("\(plan.minutes) min").font(.title3.weight(.semibold)).monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}
