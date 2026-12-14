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
            Section("Lowering your cardio age") {
                Text("The plan aims to lower your cardio age, then keep building. Your main goal starts at your real age, then 5 and 10 years below it, never under 25. You can change it. Goals are aims, not predictions.")
                Text("Build: regular easy sessions until you can jog 20 minutes without stopping, or the whole jogging part of a shorter session. For people starting out quite unfit, lower intensities are enough to improve fitness (ACSM 2011).")
                Text("Raise: after two finished sessions at that base, one session a week becomes intervals: 4-minute hard efforts, breathing hard and only able to say a few words, with 3-minute easy jogs between them, 2 to 4 of them. Easy walk uses brisk or uphill walking. Never on back-to-back days.")
                Text("This is the NTNU 4×4 method. In an 8-week study of 40 young, moderately trained men, it raised VO₂max more than steady running with the same total work (Helgerud 2007). It’s one small study, so it shows what can work, not what will happen for you.")
                Text("On iOS 26 and later, with AirPods Pro 3, Powerbeats Pro 2 or a Bluetooth heart rate strap, hard efforts also show a heart rate target: 85–95% of your estimated maximum, 211 − 0.64 × your age (Nes 2013, 3,320 healthy adults). It’s an estimate that can be off by about 11 bpm, so your breathing stays the main guide. Medication that changes your heart rate makes it wrong; you can hide it in Workout settings.")
                Text("Keep: once your main goal is reached, the weekly interval session stays and the next goal is 5 years lower.")
                Text("Fitness checks every 5 weeks steer the plan. Each is compared with your previous check of the same kind. Two in a row about the same, with most planned sessions finished, add a second interval session a week. A lower result changes nothing; after a break or missed sessions, recheck after 2 more weeks.")
                Text("About the same means within 1.5 VO₂max points for the walk and 12-minute tests, or 1 for the jog test: typical day-to-day differences in heart rate and time. It’s an EleRun choice, not a published threshold.")
                Text("Your cardio age changes only from measured results, never from workouts.")
                Text("Before your first interval session you can answer the same short questions as the 12-minute test. A yes stops interval sessions; get medical advice first.")
                Link("Helgerud et al. · 4×4 intervals, MSSE 2007", destination: ResearchSources.helgerudIntervals)
                Link("Nes et al. · Maximum heart rate by age, HUNT 2013", destination: ResearchSources.nesMaxHeartRate)
                Link("ACSM · Exercise prescription position stand, 2011", destination: ResearchSources.acsmExercise)
            }.emberSection()
            Section("Comfort and recovery come first") {
                Text("Too much, an unfinished session or a tired check-in makes the next session a little shorter. A Hard rating repeats the session.")
                Text("The same goes for interval sessions: a Hard or Too much rating, a tired check-in, a break or warning symptoms make the next session a regular one, and their jogging stays within the 10% guide.")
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
