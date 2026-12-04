import SwiftUI

struct TrainingGuidanceView: View {
    var body: some View {
        Form {
            Section("Start small, build gradually") {
                Text("Start small. Increase gradually, based on how you feel.")
                Link("WHO · Physical activity guidelines", destination: ResearchSources.who)
                Link("AHA · Getting started and returning", destination: ResearchSources.ahaStarting)
                Link("ACSM · Exercise prescription position stand, 2011", destination: ResearchSources.acsmExercise)
            }
            Section("Your first two weeks") {
                Text("Sessions start five minutes below your time limit. Warm-up and cool-down walks are five minutes each. Walk & Jog starts with up to eight one-minute jogs. Extra time is walking.")
                Text("Short jogs follow an adapted NHS example. Choose Walk or Walk & Jog for each workout.")
                Link("NHS · Beginner running and recovery days", destination: ResearchSources.nhsStarting)
            }
            Section("What changes next") {
                Text("Comfortable completed weeks and recent check-ins allow small increases. Time increases first, then jogging. Easy Walk stays walking.")
                Text("One increase per week, capped at 10% for sessions and totals. This app limit isn’t a proven safety rule.")
                Link("Systematic review · Limits of the 10% rule", destination: ResearchSources.progressionReview)
            }
            Section("Comfort and recovery come first") {
                Text("Hard or unfinished workouts and poor recovery can shorten sessions. Missing check-ins or missed days hold increases. Go again repeats saved intervals as a separate workout.")
                Text("Warning symptoms block workouts until a newer, clear check-in. Stop if unwell; seek medical advice about symptoms.")
                Text("Distance doesn’t set pace. No fitness or recovery score is calculated.")
            }
            Section("Free and offline") {
                Text("Plans work offline. Accounts and Health access are optional. Source links need internet.")
            }
        }
        .navigationTitle("Your adaptive plan")
        .navigationBarTitleDisplayMode(.inline)
    }
}
