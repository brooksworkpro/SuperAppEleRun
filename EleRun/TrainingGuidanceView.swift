import SwiftUI

struct TrainingGuidanceView: View {
    var body: some View {
        Form {
            Section("Start small, build gradually") {
                Text("WHO recommends starting with small amounts and gradually increasing activity. AHA advises a gradual return after time away. ACSM recommends adapting exercise to your starting ability and how you respond, rather than following an automatic calendar ladder.")
                Link("WHO · Physical activity guidelines", destination: ResearchSources.who)
                Link("AHA · Getting started and returning", destination: ResearchSources.ahaStarting)
                Link("ACSM · Exercise prescription position stand, 2011", destination: ResearchSources.acsmExercise)
            }
            Section("Your first two weeks") {
                Text("Sessions start five minutes below your chosen time, with five-minute warm-up and cool-down walks. Walk & Jog begins with one-minute jogs and walking recoveries, with no more than eight jogs. Extra time is walking. Easy Walk stays walking.")
                Text("The short jogs use the NHS beginner example, adapted to your time—not the full NHS programme. Recovery time is worth considering, but EleRun never switches your chosen Walk & Jog to walking because you jogged recently. You can choose either type for each session.")
                Link("NHS · Beginner running and recovery days", destination: ResearchSources.nhsStarting)
            }
            Section("What changes next") {
                Text("A completed, comfortable week and a recent check-in are needed before an increase. The planner reviews the last two weeks, keeps your selected days and changes only the main work. It builds time toward your chosen limit first, then may replace a little walking with jogging. Easy Walk does not turn into running.")
                Text("At most one increase is introduced per training week. Planned weekly time and jogging increases are limited to 10% of the preceding completed week, and no single session increase exceeds 10%. This is a conservative app ceiling you requested, not a WHO, AHA or ACSM formula or a guarantee against injury. Research does not establish one universally safe progression percentage.")
                Link("Systematic review · Limits of the 10% rule", destination: ResearchSources.progressionReview)
            }
            Section("Comfort and recovery come first") {
                Text("Hard effort, an unfinished session or poor recovery can shorten the next session without removing jogging from Walk & Jog. Vigorous activity, missing feedback, missed days or an already increased distance hold progression. A missed scheduled day after several days away prompts a gentler return. You can repeat a saved workout with Go again; extra sessions are separate journal entries, never automatic catch-up training.")
                Text("Warning symptoms stop the workout recommendation until a newer check-in no longer reports them. If you feel unwell, stop; a plan cannot assess whether exercise is safe for you. Seek medical advice about symptoms or returning after illness or injury.")
                Text("These practical scheduling safeguards apply the guidance; the exact app schedule has not been clinically validated or endorsed by these organizations. Distance never sets a faster pace, and no fitness or recovery score is calculated.")
            }
            Section("Free and offline") {
                Text("All planning uses the journal on your iPhone. No account, Health permission, payment or internet connection is needed. Source links need internet, but the guidance and planner do not. Backup remains optional.")
            }
        }
        .navigationTitle("Your adaptive plan")
        .navigationBarTitleDisplayMode(.inline)
    }
}
