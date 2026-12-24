import SwiftUI

struct FAQView: View {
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
        Group {
            List {
                if search.isEmpty { hero.emberSection() }
                ForEach(categories, id: \.self) { category in
                    Section(category) {
                        ForEach(filtered.filter { $0.category == category }) { question in
                            DisclosureGroup {
                                Text(question.answer).font(RunType.subheadline).foregroundStyle(RunStyle.secondaryText)
                                    .padding(.vertical, Space.x8).textSelection(.enabled)
                            } label: {
                                Text(question.title).font(RunType.body).foregroundStyle(RunStyle.primaryText)
                            }
                        }
                    }.emberSection()
                }
            }
            .emberList().tint(RunStyle.primaryText)
            .overlay { if filtered.isEmpty { ContentUnavailableView.search(text: search) } }
            .searchable(text: $search, prompt: "Search questions")
            .navigationTitle("Help & support").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
        }
    }
    private var hero: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "questionmark.bubble.fill").font(RunType.largeTitle).foregroundStyle(RunStyle.primaryText)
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
    static let categories = ["Getting started", "Workouts & coaching", "Results & progress", "Profile & data"]
    static let all: [FAQItem] = [
        FAQItem(id: "subscription", category: "Getting started", title: "How does the subscription work?",
            answer: "One monthly subscription includes everything, on iPhone and Apple Watch. New subscribers start with a trial. It renews every month until you cancel. The App Store checks it when you’re online; workouts don’t need a connection."),
        FAQItem(id: "cancel", category: "Getting started", title: "How do I cancel or change my subscription?",
            answer: "Tap You → EleRun Monthly, or open Settings on your iPhone, tap your name, then Subscriptions. Cancel at least 24 hours before it renews. EleRun works until the time you paid for ends, and your data stays on your phone after that."),
        FAQItem(id: "tips", category: "Getting started", title: "What are tips?",
            answer: "An optional, one-time thank-you in You → Support EleRun. Tips are separate from your subscription and unlock nothing."),
        FAQItem(id: "demo", category: "Getting started", title: "Why are there already workouts?",
            answer: "Sample workouts. Tap Make it yours to set up your profile."),
        FAQItem(id: "plan", category: "Getting started", title: "How do I choose my plan and schedule?",
            answer: "Open You → Schedule. Choose your days and session length. Set how long you can jog in You → Workout settings."),
        FAQItem(id: "jogging", category: "Getting started", title: "How does Walk & jog add jogging?",
            answer: "It starts from how long you can jog now, with no more jogging than the matching Couch to 5K session: Not yet starts like week 1, and 20 minutes or more with one 20-minute jog. Every two finished sessions not rated Hard or Too much add jogging, up to 10% above your most in one session in the past 30 days. That guide comes from an observational study of 5,205 runners, not a guarantee. A weekly 10% rule didn’t reduce injuries in a trial with novice runners."),
        FAQItem(id: "gps", category: "Workouts & coaching", title: "How do outdoor workouts record my route?",
            answer: "Choose Outdoor and allow location access. Carry your phone, or record on Apple Watch."),
        FAQItem(id: "watch", category: "Workouts & coaching", title: "Can I leave my phone at home and use Apple Watch?",
            answer: "Yes. Before you leave, tap Send to Apple Watch on the workout screen and wait for Start on Watch. Start within 24 hours. Without a plan, open EleRun on the watch and tap Quick workout. It syncs when your phone is nearby again."),
        FAQItem(id: "pause", category: "Workouts & coaching", title: "How does automatic pause and resume work?",
            answer: "Enable it in You → Workout settings. Stop to pause; move to resume."),
        FAQItem(id: "voice", category: "Workouts & coaching", title: "Why can’t I hear the coach over my music?",
            answer: "Choose a voice in You → Voice coach. Check your volume. Music lowers during cues."),
        FAQItem(id: "cardioPlan", category: "Getting started", title: "How does the plan lower my cardio age?",
            answer: "In phases. Build: regular easy sessions until you can jog 20 minutes without stopping; for people starting out unfit, easier exercise is enough to improve fitness (ACSM 2011 position stand). Raise: one session a week becomes 4-minute hard efforts with 3-minute easy jogs between them, the NTNU 4×4 method, which raised VO₂max more than steady running with the same total work in a small 8-week study (Helgerud 2007). Keep: after your main goal, intervals stay weekly. Goals are aims, not predictions, and your cardio age changes only from measured results."),
        FAQItem(id: "intervals", category: "Workouts & coaching", title: "How hard is a hard effort?",
            answer: "Breathing hard, only able to say a few words at a time. A tone marks each effort; the easy jogs between them are for recovering. Rate the session afterwards: Hard or Too much makes the next session a regular one. With EleRun on Apple Watch, or on iOS 26 and later with AirPods Pro 3, Powerbeats Pro 2 or a Bluetooth heart rate strap, the screen also shows a target of 85–95% of your estimated maximum heart rate (211 − 0.64 × age, Nes 2013). It’s an estimate, typically off by about 11 bpm, so breathing stays the guide."),
        FAQItem(id: "alerts", category: "Workouts & coaching", title: "What tells me to switch from walking to jogging?",
            answer: "Follow the phase countdown. Coaching adds a tone and spoken cues."),
        FAQItem(id: "locked", category: "Workouts & coaching", title: "Can I lock my phone or use another app?",
            answer: "Outdoor tracking can continue while locked. Don’t force-quit EleRun."),
        FAQItem(id: "indoor", category: "Workouts & coaching", title: "How do I save treadmill miles or kilometers?",
            answer: "Choose Indoor / manual. Enter treadmill distance when you finish."),
        FAQItem(id: "finish", category: "Workouts & coaching", title: "How do I finish and save a workout?",
            answer: "Hold the end button until the ring closes, then answer the short questions. The last answer saves the workout."),
        FAQItem(id: "colors", category: "Results & progress", title: "What do the route colors mean?",
            answer: "On a saved workout’s map, Intervals marks your jogs, walks, warm-up and cool-down. Pace compares speeds within that workout: blue is slower, gray is usual and your accent color is faster."),
        FAQItem(id: "method", category: "Results & progress", title: "How is my cardio age worked out?",
            answer: "It’s the age at which the average person of your sex is as fit as you, estimated from your profile or a fitness check. You → How EleRun works explains the method, the sources and how close it is."),
        FAQItem(id: "age", category: "Results & progress", title: "Do I need to know my VO2 max?",
            answer: "No. Complete your profile for an estimate."),
        FAQItem(id: "checks", category: "Results & progress", title: "What do fitness checks change in my plan?",
            answer: "Each check is compared with your previous check of the same kind. Better: the plan stays the same. About the same twice in a row with most sessions finished: in Raise or Keep, a second interval session a week; in Build, building continues. Lower: no change; after a break or missed sessions, recheck after 2 more weeks."),
        FAQItem(id: "milestones", category: "Results & progress", title: "When does EleRun celebrate fitness progress?",
            answer: "When a new result lowers your best cardio-age estimate."),
        FAQItem(id: "tests", category: "Results & progress", title: "Can I complete a fitness test in EleRun?",
            answer: "Yes. Open You → Fitness check and choose a test. GPS tracks it. The walk and jog tests also use your heart rate at the finish."),
        FAQItem(id: "minutes", category: "Results & progress", title: "How are activity minutes counted?",
            answer: "Moderate minutes count once. Vigorous minutes count twice."),
        FAQItem(id: "levels", category: "Results & progress", title: "How do levels, tiers and badges work?",
            answer: "Workouts and check-ins earn XP. Tap a badge for its requirements."),
        FAQItem(id: "health", category: "Profile & data", title: "Is Apple Health required?",
            answer: "No. You can enter everything manually."),
        FAQItem(id: "measurements", category: "Profile & data", title: "Where do I edit my measurements or check-in?",
            answer: "Open You → Measurements or Weekly check-in."),
        FAQItem(id: "edit", category: "Profile & data", title: "Can I edit or delete a saved workout?",
            answer: "Open Plan, tap a workout, then edit or delete."),
        FAQItem(id: "data", category: "Profile & data", title: "Where is my data saved?",
            answer: "On this phone, and in your iPhone backup. Workouts recorded on Apple Watch alone stay there until they sync. You → Data can also export a backup file to restore later.")
    ]
}
