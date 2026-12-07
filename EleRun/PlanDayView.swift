import SwiftUI

struct PlanDayView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let date: Date
    let scheduled: Bool
    @State private var workout = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RunStyle.sectionSpacing) {
                Text(scheduled ? WorkoutKind.displayName(store.trainingPlan(at: date).title) : "Rest day").font(.largeTitle.bold())
                if scheduled {
                    MetricTile(title: "Planned duration", value: "\(store.trainingPlan(at: date).minutes)", unit: "min").runCard()
                } else {
                    Text(date > .now && !Calendar.current.isDateInToday(date)
                         ? "No workout planned" : "No scheduled workout today.")
                        .foregroundStyle(.secondary)
                }
                if scheduled {
                    Text(store.trainingPlan(at: date).reason).font(.subheadline)
                    PlanTimeline(phases: store.trainingPlan(at: date).phases)
                    ForEach(store.trainingPlan(at: date).phases) { phase in
                        HStack {
                            Text(phase.title).font(.subheadline)
                            Spacer()
                            Text(WorkoutRecord.clock(phase.seconds)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Divider()
                    }
                }
                Text("Keep a conversational pace.")
                    .font(.subheadline).foregroundStyle(.secondary)
                PrimaryButton(title: "Open workout timer") { workout = true }
            }.padding(24)
        }.emberScreen()
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(isPresented: $workout) { WorkoutFlowView() }
    }
}
