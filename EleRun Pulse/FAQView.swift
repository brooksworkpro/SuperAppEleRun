import SwiftUI

struct FAQView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "questionmark.bubble.fill").font(.largeTitle).foregroundStyle(RunStyle.orange)
                        Text("A little help for\nevery step.").font(.title2.bold())
                    }.padding(.vertical, 12)
                }
                ForEach(questions) { question in
                    DisclosureGroup(question.title) {
                        Text(question.answer).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle("Help & support").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var questions: [FAQItem] {
        [
            FAQItem(id: "free", title: "Is EleRun free?", answer: "Yes. All features in this version are free, with no subscription, purchase, or Pro unlock."),
            FAQItem(id: "demo", title: "Why do I already have workouts?", answer: "The first launch includes a clearly marked sample journey so you can explore. Tap Make it yours on Today or You to enter your measurements and start a clean personal journal. Saving that form removes the sample workouts and fitness results."),
            FAQItem(id: "track", title: "Does this version track GPS or auto-pause?", answer: "Not yet. The current workout is a timer with manual distance entry. It does not track location, detect stops, draw a route, play voice cues, or show lock-screen controls. Pause manually when you stop."),
            FAQItem(id: "timer", title: "What happens if I close or lock my phone?", answer: "The timer saves its start and pause times on this iPhone. When you return, elapsed time is calculated from those timestamps, capped at the planned workout duration. This is timekeeping, not background movement or GPS tracking. No sound or vibration is provided while away."),
            FAQItem(id: "indoor", title: "Can I use a treadmill?", answer: "Yes. Use the timer, pause manually, and enter the treadmill's distance when you choose End Workout. Distance is optional; EleRun won't invent it. You can edit active time and overall effort before tapping Finished."),
            FAQItem(id: "walking", title: "Does walking count?", answer: "Absolutely. Walking counts as activity. If it feels moderate—for example, you can talk but not sing—you can report moderate effort. A slow or easy walk may be light and earn no heart minutes, but it still belongs in your movement journal."),
            FAQItem(id: "minutes", title: "What are heart minutes?", answer: "They are moderate-equivalent activity minutes: reported moderate minutes plus twice reported vigorous minutes. Light minutes aren't included. Intensity is self-reported for the whole workout, so be conservative when warm-up and recovery are easy."),
            FAQItem(id: "age", title: "Is cardio age my heart's real age?", answer: "No. It is an estimated fitness comparison using your entered VO₂max and HUNT reference averages. It is not a diagnosis, a biological-age measurement, or a prediction of your lifespan. See How EleRun works for the exact method and limitations."),
            FAQItem(id: "measurements", title: "Where do I update my measurements?", answer: "Open You → Measurements, or Fitness check → View & edit measurements. Waist changes in stable 0.5-inch steps. Values you enter are authoritative. Apple Health is not connected in this version."),
            FAQItem(id: "edit", title: "Can I change a saved workout?", answer: "Yes. Open Plan and tap any recent run to edit its name, date, active time, distance, effort, or notes. You can also delete it there. Use + beside Recent runs to log an activity you completed elsewhere."),
            FAQItem(id: "checkin", title: "Can I redo my weekly check-in?", answer: "Yes. Tap Weekly check-in again. EleRun tells you it is already saved and offers Edit check-in. Your previous answers are filled in, and saving replaces this week's answers."),
            FAQItem(id: "data", title: "Where is my journal saved?", answer: "On this iPhone in the app's protected local storage. There is no EleRun account, cloud sync, or shared feed in this version. Deleting the app may remove the local journal."),
            FAQItem(id: "levels", title: "How do levels and badges work?", answer: "You earn 5 XP per reported heart minute, capped at 300 minutes per calendar week, plus 25 XP for a saved activity of at least 10 minutes (once per day) and 40 XP for a weekly check-in. Levels follow the original EleRun curve, taking longer as you progress. Awards recognize your saved activity; Spark-to-Solar tiers grow with time moving or entered distance. Tap a medal for its requirements or Your runner to choose your look. No medical readings or speed bonuses earn XP.")
        ]
    }
}

private struct FAQItem: Identifiable {
    let id: String
    let title: String
    let answer: String
}
