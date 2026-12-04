import SwiftUI

struct ScienceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    introduction
                    activityGuidance
                    effortGuidance
                    usingEleRun
                    fitnessEstimate
                    cardioAge
                    limitations
                    sources
                }.padding(22).padding(.bottom, 24)
            }.background(RunStyle.canvas(scheme))
                .navigationTitle("How EleRun works").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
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
            Text("WHO recommends 150–300 minutes of moderate activity a week, or 75–150 minutes of vigorous activity, or a mix. Some activity is better than none. Strength work on at least 2 days a week is also recommended.")
        }.font(.subheadline).runCard()
    }

    private var effortGuidance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How to judge effort").font(.title2.bold())
            Text("Moderate means you can still talk. Vigorous means talking is hard. EleRun uses how the workout felt, not pace.")
        }.font(.subheadline).runCard()
    }

    private var usingEleRun: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Using EleRun").font(.title2.bold())
            Text("1. Add your profile and pick your days.\n2. Start a walk or walk-and-jog.\n3. Review and save.\n4. Check in once a week.\nThe plan adjusts a little after each workout.")
            NavigationLink("Guidance behind your adaptive plan") { TrainingGuidanceView() }
        }.font(.subheadline).runCard()
    }

    private var fitnessEstimate: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Fitness estimate").font(.title2.bold())
            Text("EleRun can estimate your VO₂max from age, waist, resting heart rate, and usual exercise habits using a published equation. A lab or wearable number is better if you have one.")
        }.font(.subheadline).runCard()
    }

    private var cardioAge: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cardio age").font(.title2.bold())
            Text("Cardio age compares your estimated VO₂max to average values from a study. It is not your real age or the age of your heart.")
        }.font(.subheadline).runCard()
    }

    private var limitations: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Limitations").font(.title2.bold())
            Text("Saving a workout does not automatically change your fitness estimate. EleRun does not diagnose anything or decide if exercise is safe for you. Always talk to a doctor if you have symptoms or questions.")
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
