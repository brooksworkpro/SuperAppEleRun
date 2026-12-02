import SwiftUI

struct FAQView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    private var filtered: [FAQItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? FAQItem.all : FAQItem.all.filter {
            ($0.title + " " + $0.answer + " " + $0.category).localizedCaseInsensitiveContains(query)
        }
    }
    private var categories: [String] {
        FAQItem.categories.filter { category in filtered.contains { $0.category == category } }
    }
    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty { hero }
                ForEach(categories, id: \.self) { category in
                    Section(category) {
                        ForEach(filtered.filter { $0.category == category }) { question in
                            DisclosureGroup(question.title) {
                                Text(question.answer).font(.subheadline).foregroundStyle(.secondary)
                                    .padding(.vertical, 8).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .overlay { if filtered.isEmpty { ContentUnavailableView.search(text: search) } }
            .searchable(text: $search, prompt: "Search questions")
            .navigationTitle("Help & support").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var hero: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "questionmark.bubble.fill").font(.largeTitle).foregroundStyle(RunStyle.orange)
                Text("Common questions").font(.title2.bold())
                Text("Tap a question or search for an answer.").font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 12)
        }
    }
}

private struct FAQItem: Identifiable {
    let id: String
    let category: String
    let title: String
    let answer: String
    static let categories = ["Getting started", "Workouts & coaching", "Results & progress", "Your journal"]
    static let all: [FAQItem] = [
        FAQItem(id: "free", category: "Getting started", title: "Is EleRun free?",
            answer: "Yes. Everything is free. You can leave an optional tip if you want to support the app, but tips don’t unlock anything. No subscriptions."),
        FAQItem(id: "demo", category: "Getting started", title: "Why are there already workouts?",
            answer: "Those are sample workouts so you can see how the app works. Tap “Make it yours” or go to You and enter your own info to replace them."),
        FAQItem(id: "plan", category: "Getting started", title: "How do I choose my plan and schedule?",
            answer: "Go to You → My profile. Pick your run days and how long you want to work out. You can also choose walking only. Change it anytime."),
        FAQItem(id: "gps", category: "Workouts & coaching", title: "How do outdoor workouts record my route?",
            answer: "Choose Outdoor before you start and allow location access. Keep your phone with you. You can fix the distance at the end if needed."),
        FAQItem(id: "pause", category: "Workouts & coaching", title: "How does automatic pause and resume work?",
            answer: "Turn it on in You → Workout & coaching. The app pauses when you stop moving and resumes when you start again."),
        FAQItem(id: "voice", category: "Workouts & coaching", title: "Why can’t I hear the coach over my music?",
            answer: "Go to You → Voice coach and pick a voice. Turn the volume up. The app will lower your music while the coach talks, then turn it back up."),
        FAQItem(id: "alerts", category: "Workouts & coaching", title: "What tells me to switch from walking to jogging?",
            answer: "The phase name and countdown show when to switch. With voice coaching on, a short tone plays before the coach speaks. Phase changes also use vibration when available."),
        FAQItem(id: "locked", category: "Workouts & coaching", title: "Can I lock my phone or use another app?",
            answer: "Yes. Outdoor workouts keep tracking in the background. Just don’t force-quit the app."),
        FAQItem(id: "indoor", category: "Workouts & coaching", title: "How do I save treadmill miles or kilometers?",
            answer: "Choose Indoor / manual. At the end, type in the distance from the treadmill and save."),
        FAQItem(id: "finish", category: "Workouts & coaching", title: "How do I finish and save a workout?",
            answer: "Tap End Workout, review it, then tap Finished."),
        FAQItem(id: "colors", category: "Results & progress", title: "What do the route colors mean?",
            answer: "Blue is slower, green is your normal pace, orange is faster. It’s just based on your speed in that workout."),
        FAQItem(id: "age", category: "Results & progress", title: "Do I need to know my VO2 max?",
            answer: "No. The app estimates it for you. You can enter one later if you have it."),
        FAQItem(id: "milestones", category: "Results & progress", title: "When does EleRun celebrate fitness progress?",
            answer: "When your cardio age improves compared to your previous best."),
        FAQItem(id: "tests", category: "Results & progress", title: "Can I complete a fitness test in EleRun?",
            answer: "Yes. Fitness check has guided tests you can do. Follow the instructions on screen."),
        FAQItem(id: "minutes", category: "Results & progress", title: "How are activity minutes counted?",
            answer: "Moderate minutes count once, vigorous minutes count twice. This matches standard guidelines."),
        FAQItem(id: "levels", category: "Results & progress", title: "How do levels, tiers and badges work?",
            answer: "You earn points from moving and checking in. Higher levels take more points. Tap any badge to see how to earn it."),
        FAQItem(id: "health", category: "Your journal", title: "Is Apple Health required?",
            answer: "No. You can enter everything manually. Your own numbers are used first."),
        FAQItem(id: "measurements", category: "Your journal", title: "Where do I edit my measurements or check-in?",
            answer: "Go to You → My measurements or Fitness check. You can update them anytime."),
        FAQItem(id: "edit", category: "Your journal", title: "Can I edit or delete a saved workout?",
            answer: "Yes. Go to Plan, tap the workout, and edit or delete it."),
        FAQItem(id: "data", category: "Your journal", title: "Where is my journal saved?",
            answer: "On your phone. You can create a free email account to back up your progress and restore it on a new device. Signing in is optional.")
    ]
}
