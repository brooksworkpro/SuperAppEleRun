import SwiftUI

struct ScienceView: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    introduction
                    activityGuidance
                    effortGuidance
                    terrainEffort
                    usingEleRun
                    fitnessEstimate
                    cardioAge
                    limitations
                    sources
                }.padding(22).padding(.bottom, 24)
            }.background(RunStyle.canvas(scheme))
                .navigationTitle("How EleRun works").navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "book.closed").font(.system(size: 42)).foregroundStyle(RunStyle.orange)
            Text("How the app works.").font(.largeTitle.bold()).tracking(-0.8)
        }
    }

    private var activityGuidance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What WHO recommends").font(.title2.bold())
            Text("Aim for 150–300 moderate or 75–150 vigorous minutes weekly. A mix counts too. Add strength work twice a week.")
        }.font(.subheadline).runCard()
    }

    private var effortGuidance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How to judge effort").font(.title2.bold())
            Text("Moderate: you can talk. Vigorous: talking is hard. EleRun uses reported effort, not pace.")
        }.font(.subheadline).runCard()
    }

    private var terrainEffort: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Terrain effort").font(.title2.bold())
            Text("Distance plus 1 km for each 100 m climbed, using the ITRA kilometre-effort convention.")
            Text("This route comparison helps hold plan increases after hillier weeks. It doesn’t change reported intensity, activity minutes or fitness estimates.")
            Link("ITRA · Kilometre-effort", destination: ResearchSources.terrainEffort)
        }.font(.subheadline).runCard()
    }

    private var usingEleRun: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Using EleRun").font(.title2.bold())
            Text("1. Set your schedule.\n2. Start a walk or walk-and-jog.\n3. Review and save.\n4. Check in weekly.")
            NavigationLink("Guidance behind your adaptive plan") { TrainingGuidanceView() }
        }.font(.subheadline).runCard()
    }

    private var fitnessEstimate: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Fitness estimate").font(.title2.bold())
            Text("Completed fitness tests become your current baseline. Without a result, estimates use your profile.")
            Text("Tests use GPS distance and continuous timing. GPS is approximate; flat routes and consistent conditions improve comparisons.")
            Text("Rockport and BYU use finish heart rate. Cooper records it but calculates from 12-minute distance only.")
        }.font(.subheadline).runCard()
    }

    private var cardioAge: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cardio age").font(.title2.bold())
            Text("Cardio age is an estimate, not your real age.")
        }.font(.subheadline).runCard()
    }

    private var limitations: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Limitations").font(.title2.bold())
            Text("Workouts don’t automatically change your fitness estimate.")
        }.font(.subheadline).runCard()
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sources").font(.title2.bold())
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
            }.padding(.vertical, 7)
        }.foregroundStyle(RunStyle.orange)
    }
}
