import SwiftUI

struct ScienceView: View {
    var body: some View {
        Form {
            Section("What it means") {
                Text("Cardio age is the age at which the average person of your sex is as fit as you. The averages come from treadmill tests of 3,810 healthy adults in Norway (Loe 2013).")
            }.emberSection()
            Section("From your profile") {
                Text("EleRun estimates your VO₂max from your age, sex, waist, resting heart rate and exercise habits, using a published formula (Nes 2011).")
            }.emberSection()
            Section("From a fitness check") {
                Text("The walk uses your time, finishing heart rate, weight, age and sex (Kline 1987). The jog uses all of those except age (George 1993). The 12-minute test uses your distance (Cooper 1968).")
            }.emberSection()
            Section("How close it is") {
                Text("For one person, the profile formula is typically off by 5 to 6 VO₂max points. That can change a cardio age by 10 years or more. Use it to follow your own trend, not as a medical measurement.")
            }.emberSection()
            Section("Sources") {
                source("WHO · Guidelines on physical activity, 2020", ResearchSources.who)
                source("American Heart Association · Activity recommendations", ResearchSources.aha)
                source("Nes et al. · HUNT prediction study, 2011", ResearchSources.huntEstimate)
                source("DeLannoy & Ross · Activity scoring and limitations, 2020", ResearchSources.activityScoring)
                source("Peterman et al. · Equations and accuracy, JAHA 2020", ResearchSources.estimateAccuracy)
                source("Loe et al. · HUNT3 reference data, PLOS ONE 2013", ResearchSources.huntReference)
                source("Kline et al. · Medicine & Science in Sports & Exercise, 1987", ResearchSources.rockport)
                source("George et al. · Brigham Young University, 1993", ResearchSources.byuJog)
                source("University of Houston · Equations and test instructions", ResearchSources.fieldTestGuide)
                source("Cooper · JAMA, 1968", ResearchSources.cooper)
                source("The Cooper Institute · Test administration and safety", ResearchSources.cooperGuide)
            }.emberSection()
        }
        .emberList()
        .navigationTitle("How EleRun works")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func source(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(alignment: .top, spacing: 10) {
                Text(title).font(.caption.weight(.semibold))
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right").font(.caption)
            }.frame(minHeight: 44)
        }.foregroundStyle(RunStyle.accentText)
    }
}
