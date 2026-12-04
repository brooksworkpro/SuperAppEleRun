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
            answer: "All features are free. Tips are optional. No subscriptions."),
        FAQItem(id: "demo", category: "Getting started", title: "Why are there already workouts?",
            answer: "Sample workouts. Tap Make it yours to start your own journal."),
        FAQItem(id: "plan", category: "Getting started", title: "How do I choose my plan and schedule?",
            answer: "You → My profile. Choose your days and session length."),
        FAQItem(id: "gps", category: "Workouts & coaching", title: "How do outdoor workouts record my route?",
            answer: "Choose Outdoor and allow location access. Carry your phone."),
        FAQItem(id: "pause", category: "Workouts & coaching", title: "How does automatic pause and resume work?",
            answer: "Enable it in You → Workout & coaching. Stop to pause; move to resume."),
        FAQItem(id: "voice", category: "Workouts & coaching", title: "Why can’t I hear the coach over my music?",
            answer: "Choose a voice in You → Voice coach. Check your volume. Music lowers during cues."),
        FAQItem(id: "alerts", category: "Workouts & coaching", title: "What tells me to switch from walking to jogging?",
            answer: "Follow the phase countdown. Coaching adds a tone and spoken cues."),
        FAQItem(id: "locked", category: "Workouts & coaching", title: "Can I lock my phone or use another app?",
            answer: "Outdoor tracking can continue while locked. Don’t force-quit EleRun."),
        FAQItem(id: "indoor", category: "Workouts & coaching", title: "How do I save treadmill miles or kilometers?",
            answer: "Choose Indoor / manual. Enter treadmill distance when you finish."),
        FAQItem(id: "finish", category: "Workouts & coaching", title: "How do I finish and save a workout?",
            answer: "Tap End Workout, review it, then tap Finished."),
        FAQItem(id: "colors", category: "Results & progress", title: "What do the route colors mean?",
            answer: "Blue: slower. Green: usual. Orange: faster. Compared within this workout."),
        FAQItem(id: "age", category: "Results & progress", title: "Do I need to know my VO2 max?",
            answer: "No. Complete your profile for an estimate."),
        FAQItem(id: "milestones", category: "Results & progress", title: "When does EleRun celebrate fitness progress?",
            answer: "When a new result lowers your best cardio-age estimate."),
        FAQItem(id: "tests", category: "Results & progress", title: "Can I complete a fitness test in EleRun?",
            answer: "Yes. Open Fitness check and follow a test’s instructions."),
        FAQItem(id: "minutes", category: "Results & progress", title: "How are activity minutes counted?",
            answer: "Moderate minutes count once. Vigorous minutes count twice."),
        FAQItem(id: "levels", category: "Results & progress", title: "How do levels, tiers and badges work?",
            answer: "Workouts and check-ins earn XP. Tap a badge for its requirements."),
        FAQItem(id: "health", category: "Your journal", title: "Is Apple Health required?",
            answer: "No. You can enter everything manually."),
        FAQItem(id: "measurements", category: "Your journal", title: "Where do I edit my measurements or check-in?",
            answer: "Open You → My measurements or Weekly check-in."),
        FAQItem(id: "edit", category: "Your journal", title: "Can I edit or delete a saved workout?",
            answer: "Open Plan, tap a workout, then edit or delete."),
        FAQItem(id: "data", category: "Your journal", title: "Where is my journal saved?",
            answer: "On this phone. Optional email backup supports new-phone restore.")
    ]
}
