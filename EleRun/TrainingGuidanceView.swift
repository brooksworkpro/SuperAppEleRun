import SwiftUI

struct TrainingGuidanceView: View {
    var body: some View {
        Form {
            Section("Start small, build gradually") {
                Text("Start small. Increase gradually, based on how you feel.")
                Link("WHO · Physical activity guidelines", destination: ResearchSources.who)
                Link("AHA · Getting started and returning", destination: ResearchSources.ahaStarting)
                Link("ACSM · Exercise prescription position stand, 2011", destination: ResearchSources.acsmExercise)
            }.emberSection()
            Section("Where you start") {
                Text("Every session uses your whole chosen time: five-minute warm-up and cool-down walks, with walking filling whatever isn’t jogging. Choose Easy walk or Walk & jog for each workout.")
                Text("Walk & jog starts from how long you can jog without stopping. However long your session is, the first one jogs no more than the matching NHS Couch to 5K session. Walking fills the rest, and shorter sessions fit fewer jogs.")
                Text("Not yet: eight 1-minute jogs (week 1).\n1–2 minutes: six 90-second jogs (week 2).\nAbout 5 minutes: three 5-minute jogs (week 5).\nAbout 10 minutes: two 10-minute jogs (week 6).\n20 minutes or more: one 20-minute jog (week 5).")
                Text("Cardio age doesn’t set your start: heart fitness doesn’t show whether your legs are used to running.")
                Link("NHS · Couch to 5K running plan", destination: ResearchSources.nhsStarting)
            }.emberSection()
            Section("What changes next") {
                Text("After every two finished sessions not rated Hard or Too much, the next one adds jogging. A missing rating counts as Just right. Easy walk stays walking.")
                Text("No session plans more than 10% above the most jogging you finished in one session in the past 30 days. EleRun counts jogging time in place of distance.")
                Text("This follows a 2025 study of 5,205 runners: single runs more than 10% longer than the longest in the past 30 days were linked to more overuse injuries; week-to-week changes weren’t. It’s an observational study, so it can’t promise fewer injuries.")
                Text("A weekly 10% rule didn’t reduce injuries in a trial with 532 novice runners.")
                Text("Walk breaks follow Couch to 5K: 90 seconds after jogs under 90 seconds, 2 minutes after jogs up to 5 minutes, 3 minutes after longer jogs. When a session is too short for them, they shorten evenly, never below a minute. Time left over is a walk before the cool-down.")
                Text("As jogging grows, jogs get fewer and longer, then become one continuous jog. No jog is planned longer than 1.5 times your longest jog in the past 30 days; past that, a 1-minute walk splits it. This is a practical rule, not a research finding.")
                Link("Frandsen et al. · Single-run spikes, BJSM 2025", destination: ResearchSources.sessionSpikes)
                Link("Buist et al. · Weekly 10% rule trial, 2008", destination: ResearchSources.weeklyRuleTrial)
                Link("Systematic review · Limits of the 10% rule", destination: ResearchSources.progressionReview)
            }.emberSection()
            Section("Comfort and recovery come first") {
                Text("Too much, an unfinished session or a tired check-in makes the next session a little shorter. A Hard rating repeats the session.")
                Text("Moving or missing a session never resets your progress. A week or more off steps back a little. Go again repeats saved intervals as a separate workout.")
                Text("Distance doesn’t set pace. No fitness or recovery score is calculated.")
            }.emberSection()
            Section("Free and offline") {
                Text("Plans work offline. Accounts and Health access are optional. Source links need internet.")
            }.emberSection()
        }
        .emberList()
        .navigationTitle("Your adaptive plan")
        .navigationBarTitleDisplayMode(.inline)
    }
}
