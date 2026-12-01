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
            .searchable(text: $search, prompt: "Voice, distance, cardio age…")
            .navigationTitle("Help & support").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var hero: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "questionmark.bubble.fill").font(.largeTitle).foregroundStyle(RunStyle.orange)
                Text("A little help for\nevery step.").font(.title2.bold())
                Text("Quick answers, so you can get back to your day.").font(.subheadline).foregroundStyle(.secondary)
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
            answer: "Yes. Every feature is free. Optional one-time tips help support EleRun, but never unlock features, badges or rewards. There are no subscriptions or automatic renewals. To leave a tip, open You and tap Support EleRun beneath Free. For every step. Apple handles checkout and shows the price in your local currency. These tips support the developer; they are not charitable donations."),
        FAQItem(id: "demo", category: "Getting started", title: "Why are there already workouts?",
            answer: "Your first launch includes a clearly labeled sample journey. Tap Make it yours on Today, or Start my own journal on You, to enter your own details. Only saving that form clears the sample workouts and fitness results. Editing samples does not turn them into verified personal progress."),
        FAQItem(id: "plan", category: "Getting started", title: "How do I choose my plan and schedule?",
            answer: "Open You → My profile for your run days and preferred session duration. Workout & coaching has the walking-only option. Plans adapt to saved workout feedback and recovery check-ins. Choose a comfortable duration; a longer session is not automatically a better one. Pause your plan on You when you need time off; saved history stays intact."),
        FAQItem(id: "gps", category: "Workouts & coaching", title: "How do outdoor workouts record my route?",
            answer: "Choose Outdoor GPS before starting and allow location access. Carry your iPhone. EleRun filters inaccurate fixes, estimates distance and ascent, and shows mile or kilometer splits following You → Units. GPS can be less reliable near buildings, trees or tunnels. Missing route sections are not joined with invented lines. Review the distance before saving; you can correct it without altering the original GPS route."),
        FAQItem(id: "pause", category: "Workouts & coaching", title: "How does automatic pause and resume work?",
            answer: "Enable Automatic pause & resume in You → Workout & coaching and allow Motion & Fitness access. It watches motion and step-stop events during warm-up, walks, jogs and cool-down, with outdoor GPS movement as a cross-check. Stops and starts need a short confirmation period, so a transition is not instantaneous. Lost GPS alone never means you stopped. Carry your phone; a phone left on a treadmill shelf cannot sense your steps. If motion access is unavailable, use the pause button or lock-screen control."),
        FAQItem(id: "voice", category: "Workouts & coaching", title: "Why can’t I hear the coach over my music?",
            answer: "On You, find Voice coach and choose Sarah (female) or James (male). These are EleRun’s original recordings, available offline—not iPhone system voices. Enable Spoken phase cues, set Voice level to maximum, and tap the play button next to either coach to preview. Set your iPhone output volume with the side buttons while a cue plays, then check the selected headphones or speaker in Control Center. During a cue, EleRun requests that iOS lower other music and restore it afterward; spoken podcasts may pause briefly. The app cannot override your device volume, headphone limits, calls or another app’s audio behavior. Calls and route changes can interrupt a cue; check the workout display before continuing."),
        FAQItem(id: "alerts", category: "Workouts & coaching", title: "What tells me to switch from walking to jogging?",
            answer: "Each phase change can play a two-note tone, request a stronger vibration, and play the new phase in your chosen original coach’s voice. Spoken phase cues controls the voice; tones and vibration still lead phase changes when speech is off. A short recorded reminder signals an approaching change, and occasional motivational coaching has its own switch. iOS may suppress vibration while locked or backgrounded; a vibration is not a guaranteed background alert. Tap a coach’s play button to check sound output before starting."),
        FAQItem(id: "locked", category: "Workouts & coaching", title: "Can I lock my phone or use another app?",
            answer: "An outdoor session requests background location so tracking and cues can continue while locked or in another app. For indoor background coaching on iOS 26 or later, allow the requested Health workout access; GPS stays off and reviewed workouts are not exported automatically. Without background workout support, keep EleRun open for indoor cues. The Live Activity offers pause/resume where available. Do not force-quit EleRun during a session. If the process is terminated, it restores a paused workout at its last saved checkpoint instead of inventing unrecorded movement."),
        FAQItem(id: "indoor", category: "Workouts & coaching", title: "How do I save treadmill miles or kilometers?",
            answer: "Choose Indoor / manual. At the end, tap End Workout and enter the treadmill’s distance in the unit shown next to the field. The field follows You → Units: mi or km. Tap Finished to save it, then find it in Plan → Recent workouts. Distance is optional; leaving it blank does not record zero miles. You can reopen the saved workout to correct distance, active time and effort. GPS distance remains separate from your manual entry."),
        FAQItem(id: "finish", category: "Workouts & coaching", title: "How do I finish and save a workout?",
            answer: "At the planned finish the timer pauses. Tap End Workout to review the session, map and distance, then Finished to save. You can end early the same way. Canceling review keeps the session paused; discarding it requires confirmation. The review does not keep recording movement after completion."),
        FAQItem(id: "colors", category: "Results & progress", title: "What do the route colors mean?",
            answer: "Blue is slower, green usual and orange faster than your typical recorded speed in this workout. Walks and jogs are compared separately; usual is within 20% of the median of at least six valid samples. Dashed lines show walks, warm-up and cool-down; solid lines show jogs. Gray means too little usable speed data. These are relative GPS speeds, not a prescribed target, effort rating, or instruction to run faster."),
        FAQItem(id: "age", category: "Results & progress", title: "Do I need to know my VO₂max?",
            answer: "No. Your profile can supply a rough estimate, or you can perform a suitable guided walk, jog or run test in Fitness check and let EleRun calculate a field-test estimate. Enter your age, waist, resting pulse and usual exercise habits in My profile. For ages 20–90, EleRun uses the published HUNT equation to estimate peak oxygen use (VO₂peak). It then compares the value with study averages to show an estimated cardio age. This is a rough calculation, not a test or your heart’s actual age. An optional entered VO₂max result takes priority, then a selected Apple Health reading, then the profile estimate. Updating profile details can change the number without showing a real fitness change. Profile estimates never create result trends or fitness celebrations. Read How EleRun works for sources and limitations."),
        FAQItem(id: "milestones", category: "Results & progress", title: "When does EleRun celebrate fitness progress?",
            answer: "A later fitness result from the same source can trigger a celebration when its cardio-age comparison is more than half a year below your previous best. The first comparison at or below your age has a separate celebration for ages 26–74. Initial results, profile estimates, edits, repeated readings and source changes do not qualify. The celebration recognizes a recorded result, not a proven change in health."),
        FAQItem(id: "tests", category: "Results & progress", title: "Can I complete a fitness test in EleRun?",
            answer: "Yes. Fitness check guides the Rockport one-mile walk (study ages 30–69), BYU one-mile jog (fit adults aged 18–29), and Cooper 12-minute run/walk. EleRun limits the original Cooper equation to adults aged 18–52 in its male study group. Read the suitability checks first; running tests are not beginner workouts. Use a flat measured outdoor course, warm up, keep the app open and time the attempt without pauses. For the mile tests, measure pulse immediately at the finish with a monitor or 10-second count. The jog study required at least 8 minutes for men or 9 for women and pulse no higher than 180 bpm; those are equation limits, not exercise targets. For Cooper, a helper should mark your measured distance at exactly 12:00. GPS is optional reference data, not proof of distance. Review the inputs before saving the calculated estimate. Interrupted or out-of-protocol attempts do not create a result. Lab, wearable and other externally reported VO₂max values can still be added separately."),
        FAQItem(id: "minutes", category: "Results & progress", title: "How are activity minutes counted?",
            answer: "Reported moderate minutes count once and vigorous minutes count twice. Light activity stays in your journal but does not add to this total. This is how EleRun compares your activity with the WHO adult guideline of 150–300 moderate minutes or 75–150 vigorous minutes per week. Your effort rating applies to the whole session; allow for easier warm-up and recovery time. GPS speed and route colors do not measure effort or choose the rating for you."),
        FAQItem(id: "levels", category: "Results & progress", title: "How do levels, tiers and badges work?",
            answer: "You earn 5 experience points (XP) per activity minute, counting up to 300 minutes per calendar week. You also earn 25 XP for saving an activity of at least 10 minutes once per day, and 40 XP for a weekly check-in. Moderate minutes count once and vigorous minutes count twice. Levels need more XP as you progress. Tiers depend on saved moving time or distance. Tap a badge or runner item to see its requirements. Medical readings, cardio-age estimates and speed do not earn XP."),
        FAQItem(id: "health", category: "Your journal", title: "Is Apple Health required?",
            answer: "No. You can keep a manual journal without connecting Health. You → Apple Health lets you request access and explicitly choose individual fields. Your entered fitness results retain priority; other entered values retain priority unless you switch the field to Health. Apple keeps read permissions private, so EleRun shows available samples and their sources instead of claiming everything is connected. Exporting a reviewed workout is a separate action."),
        FAQItem(id: "measurements", category: "Your journal", title: "Where do I edit my measurements or check-in?",
            answer: "Open You → My measurements, or Fitness check → Edit profile & exercise habits. Waist is entered in inches, in half-inch steps. Tap Weekly check-in again to edit this week’s answers. Measurements entered there also update your profile. Your baseline resting pulse stays separate from each check-in pulse reading."),
        FAQItem(id: "edit", category: "Your journal", title: "Can I edit or delete a saved workout?",
            answer: "Yes. In Plan, tap a recent workout to edit its name, date, active time, distance, effort, feedback or notes. You can delete it there too. The + beside Recent workouts adds an activity completed elsewhere. Editing the distance does not redraw a GPS route or change its recorded splits."),
        FAQItem(id: "data", category: "Your journal", title: "Where is my journal saved?",
            answer: "In protected local storage on this iPhone. There is no EleRun account, shared feed or cloud sync. Deleting the app may remove the journal. Health reads and workout exports are optional and controlled separately. If a saved file cannot be read, EleRun preserves it instead of silently replacing your history with samples.")
    ]
}
