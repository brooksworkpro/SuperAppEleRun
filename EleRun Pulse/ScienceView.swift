import SwiftUI

struct ScienceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    hero
                    activityMethod
                    effortMethod
                    fitnessMethod
                    limits
                    readingList
                }.padding(22).padding(.bottom, 24)
            }
            .background(RunStyle.canvas(scheme))
            .navigationTitle("How EleRun works").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "atom").font(.system(size: 52)).foregroundStyle(RunStyle.orange)
            Eyebrow(text: "Evidence over empty promises")
            Text("Less guesswork.\nMore understanding.").font(.system(.largeTitle, design: .rounded, weight: .bold)).tracking(-1)
            Text("Your body isn't a scoreboard. EleRun turns published exercise guidance into understandable activity goals—and makes the limits visible.")
                .foregroundStyle(.secondary)
        }
    }
    private var activityMethod: some View {
        VStack(alignment: .leading, spacing: 15) {
            Eyebrow(text: "01 · Your weekly heart minutes")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("150–300").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(RunStyle.orange)
                Text("min / week").font(.caption).foregroundStyle(.secondary)
            }
            Text("WHO recommends 150–300 minutes of moderate aerobic activity, or 75–150 vigorous minutes, or an equivalent combination, for adults.").font(.subheadline)
            Text("EleRun heart minutes = reported moderate minutes + 2 × reported vigorous minutes. Light activity earns no heart minutes, but still counts as movement. The 150 marker is the lower public-health recommendation, not a universal personal prescription.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("In this version, whole-workout intensity is self-reported. Warm-up and recovery may be light. There is no sensor-based intensity classification or live heart-rate monitoring.")
                .font(.caption).foregroundStyle(.secondary)
            sourceLink("WHO · 2020 guidelines, official summary", HealthFacts.who)
            sourceLink("AHA · recommendations, reviewed January 2024", HealthFacts.aha)
        }.runCard()
    }
    private var effortMethod: some View {
        VStack(alignment: .leading, spacing: 15) {
            Eyebrow(text: "02 · Effort belongs to you")
            Text("Can you talk,\nbut not sing?").font(.title2.bold())
            Text("The AHA describes moderate activity as breathing harder while still being able to talk. Vigorous activity makes talking much more difficult. Pace alone cannot tell us your individual effort.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("The walk/jog or easy-walk session uses your chosen duration and is an EleRun starting template, not a protocol proven for every individual. Check-ins suggesting fatigue select the easy option. Warning symptoms block the workout recommendation. Choosing a longer session is a preference, not a recommendation to increase your training dose.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("A resting-rate rise of 7 bpm is a cautious rule of thumb from the supplied blueprint. It is not a validated diagnostic threshold. Medications and health conditions can change heart-rate responses.")
                .font(.caption).foregroundStyle(.secondary)
            sourceLink("American Heart Association · exercise guidance", HealthFacts.aha)
        }.runCard()
    }
    private var fitnessMethod: some View {
        VStack(alignment: .leading, spacing: 15) {
            Eyebrow(text: "03 · The fitness-age comparison")
            Text("A reference.\nNot a diagnosis.").font(.title2.bold())
            Text("Loe and colleagues published HUNT3 aerobic-capacity reference data in 2013. Table 2 reports average VO₂max by sex and age group in a selected healthy Norwegian population.")
                .font(.subheadline).foregroundStyle(.secondary)
            referenceTable
            Text("EleRun uses your entered VO₂max result (or your selected Apple Health fallback when there are no entries) and linearly interpolates between those means, assigning group midpoints 25, 35, 45, 55, 65 and 75. The open-ended 70+ group is represented as 75. This interpolation is EleRun's presentation method—not a clinically validated age equation from the paper.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("Estimates at the limits display ≤25 or 75+. We do not extrapolate. The original reference is not representative of all populations, children, or people with cardiovascular disease. A wearable or field-test result adds its own uncertainty.")
                .font(.caption).foregroundStyle(.secondary)
            sourceLink("Loe et al. · PLOS ONE 2013 · full paper", URL(string: "https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0064319")!)
        }.runCard()
    }
    private var referenceTable: some View {
        Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 8) {
            GridRow { Text("Age"); Text("Female"); Text("Male") }.font(.caption.bold())
            ForEach(Array(referenceRows.enumerated()), id: \.element.0) { _, row in
                GridRow { Text(row.0); Text(row.1); Text(row.2) }.font(.caption.monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(15)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
    private var referenceRows: [(String, String, String)] {
        [("20–29", "43.0", "54.4"), ("30–39", "40.0", "49.1"), ("40–49", "38.4", "47.2"),
         ("50–59", "34.4", "42.6"), ("60–69", "31.1", "39.2"), ("70+", "28.3", "35.3")]
    }
    private var limits: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "What we won't pretend to know")
            Text("Honest limits make\nbetter guidance.").font(.title2.bold())
            Text("• A workout does not automatically lower your estimated age. Only fitness results, entered by you or selected from Apple Health, change it.\n\n• The ring compares your first and latest results with your age when it falls inside the reference range. Milestones acknowledge new same-source results, not simulated gains, edits, source switches, or profile changes.\n\n• Home elevation is recorded, not converted into an unsupported age correction.\n\n• EleRun does not administer a maximal running, shuttle, cycle or treadmill test. Published accuracy depends on the exact protocol, population and supervision; a correlation is not an accuracy guarantee for an individual.\n\n• The provided 12-week simulation is a blueprint artifact, not independent evidence that a coaching engine is safe or effective.\n\n• Department of Defense fitness scores describe occupational performance, not a cardiovascular-health diagnosis. No military scoring model is active here.")
                .font(.subheadline).foregroundStyle(.secondary)
        }.runCard()
    }
    private var readingList: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Read the originals")
            sourceLink("WHO · physical activity guidance", HealthFacts.who)
            sourceLink("heart.org · activity recommendations", HealthFacts.aha)
            sourceLink("NTNU · HUNT fitness research", URL(string: "https://www.ntnu.edu/cerg/fitness-numbers")!)
            Text("These are published recommendations and reference data, not a claim that EleRun has undergone clinical validation.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func sourceLink(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(alignment: .top) {
                Text(title).font(.caption.weight(.semibold))
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right").font(.caption)
            }.padding(.vertical, 7)
        }.foregroundStyle(RunStyle.orange)
    }
}
