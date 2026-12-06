import SwiftUI

struct ScienceView: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            sources
                .padding(Space.x20)
                .padding(.bottom, Space.x24)
        }
        .emberScreen()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 14) {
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
        }.runCard()
    }

    private func source(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(alignment: .top, spacing: 10) {
                Text(title).font(.caption.weight(.semibold))
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right").font(.caption)
            }.padding(.vertical, Space.x8).frame(minHeight: 52)
        }.foregroundStyle(RunStyle.accentText)
    }
}
