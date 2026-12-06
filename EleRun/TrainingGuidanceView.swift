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
            Section("Your first two weeks") {
                Text("Sessions start five minutes below your time limit. Warm-up and cool-down walks are five minutes each. Walk & jog starts with up to eight one-minute jogs. Extra time is walking.")
                Text("Short jogs follow an adapted NHS example. Choose Easy walk or Walk & jog for each workout.")
                Link("NHS · Beginner running and recovery days", destination: ResearchSources.nhsStarting)
            }.emberSection()
            Section("What changes next") {
                Text("A finished week of sessions allows a small increase. Time increases first, then jogging. Easy walk stays walking.")
                Text("Walk breaks always last at least a minute. As jogging grows, jogs get fewer and longer.")
                Text("One increase per week, capped at 10% for sessions and totals. This app limit isn’t a proven safety rule.")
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
