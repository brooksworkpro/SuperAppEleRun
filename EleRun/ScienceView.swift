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
                    fieldTests
                    cardioAge
                    limitations
                }.padding(22).padding(.bottom, 24)
            }.background(RunStyle.canvas(scheme))
                .navigationTitle("How EleRun works").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "book.closed").font(.system(size: 42)).foregroundStyle(RunStyle.orange)
            Text("Exercise guidance,\nin plain language.").font(.largeTitle.bold()).tracking(-0.8)
            Text("First, the public health recommendations. Then, what EleRun records and how its estimates are calculated. The links open the original guidance and research.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }
    private var activityGuidance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What WHO recommends for adults").font(.title2.bold())
            Text("150–300").font(.system(size: 46, weight: .semibold, design: .rounded)).foregroundStyle(RunStyle.orange)
            Text("minutes of moderate activity each week").font(.headline)
            Text("WHO recommends 150–300 minutes of moderate aerobic activity, 75–150 minutes of vigorous activity, or a combination of the two each week.")
            Text("WHO also recommends strength activities for all major muscle groups on at least two days a week. Adults aged 65 and over should also include activities that combine balance and strength on at least three days a week.")
            Text("Some activity is better than none. Start with small amounts and increase gradually. Spend less time sitting; even light movement is useful.")
            source("WHO · Guidelines on physical activity, 2020", ResearchSources.who)
        }.font(.subheadline).runCard()
    }
    private var effortGuidance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How to judge your effort").font(.title2.bold())
            Text("The American Heart Association describes moderate activity as breathing harder while still being able to talk. During vigorous activity, talking becomes much harder.")
            Text("Brisk walking can be moderate activity. The same speed can feel different to different people, so EleRun asks how the workout felt rather than using pace to decide your effort.")
            Text("The AHA recommends spreading activity through the week and increasing the amount and intensity gradually. Its advice also includes strength activity on at least two days a week.")
            source("American Heart Association · Activity recommendations", ResearchSources.aha)
        }.font(.subheadline).runCard()
    }
    private var usingEleRun: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Using EleRun").font(.title2.bold())
            instruction("1. Set up your profile", "Enter your measurements and usual exercise habits. Choose the days and session length that suit you. You do not need to know your VO₂max.")
            instruction("2. Walk or jog", "Today opens your session. Outdoor mode uses your iPhone’s GPS; indoor mode uses a timer and lets you enter distance. Sarah or James can give recorded cues.")
            instruction("3. Review and save", "Check the time, distance and effort before saving. You can edit or delete a workout later in Plan.")
            instruction("4. Review your week", "Check-ins record how you feel. Each new session reviews recent activity, completion and effort, recovery and missed days. It can add a little time or jogging, repeat a session or ease back. It does not recalculate fitness from workouts.")
            NavigationLink("Guidance behind your adaptive plan") { TrainingGuidanceView() }
            Text("Weekly activity minutes count reported moderate minutes once and vigorous minutes twice. Light activity remains in your journal but does not add to this total. The 150-minute marker is the lower adult guideline, not an individual prescription. Your effort rating applies to the whole session, including easier parts, so the total is approximate.")
                .foregroundStyle(.secondary)
            Text("Awards recognize logged activity, not changes in health. Apple Health sharing is optional. Your journal is stored on this iPhone.")
                .foregroundStyle(.secondary)
        }.font(.subheadline).runCard()
    }
    private var fitnessEstimate: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A fitness estimate without a test").font(.title2.bold())
            Text("Researchers at the Norwegian University of Science and Technology developed a HUNT equation that estimates peak oxygen use from age, waist size, resting heart rate and usual exercise habits. Peak oxygen use, called VO₂peak, describes aerobic fitness.")
            Text("EleRun uses this equation when you have no entered fitness result or selected Apple Health VO₂max reading. The activity answers describe how often, how long and how hard you usually exercise—not the workout you intend to do.")
            Text("The equation was developed in healthy Norwegian adults. Its reported standard error was about 6 mL/kg/min for men and 5 for women (rounded here). These are study error figures, not a guaranteed range for your result. Illness, medicines and differences from the study population can affect accuracy.")
                .foregroundStyle(.secondary)
            Text("A lab VO₂max result measures oxygen use during exercise. A profile or wearable estimate does not. Entering an existing result is optional and takes priority over the profile estimate.")
                .foregroundStyle(.secondary)
            source("Nes et al. · HUNT prediction study, 2011", ResearchSources.huntEstimate)
            source("DeLannoy & Ross · Activity scoring and limitations, 2020", ResearchSources.activityScoring)
            DisclosureGroup("Calculation details") { calculationDetails }
        }.font(.subheadline).runCard()
    }
    private var calculationDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Age is in years, waist in centimeters and pulse in beats per minute. Activity score = frequency × effort × duration.")
            Text("Frequency: less than weekly 0, weekly 1, 2–3 times a week 2, almost daily 3. Effort: easy 0, heavy breathing and sweating 5, near exhaustion 10. Duration: under 30 minutes 1, 30 minutes or more 1.5. This is the 0–45 scoring used in the linked 2020 paper. A zero activity score does not mean light exercise has no benefit.")
            Text("Male: 100.27 − 0.296 × age − 0.369 × waist − 0.155 × pulse + 0.226 × activity score.")
            Text("Female: 74.736 − 0.247 × age − 0.259 × waist − 0.114 × pulse + 0.198 × activity score.")
            Text("EleRun uses the profile estimate only for ages 20–90 and does not display predictions outside 10–90 mL/kg/min. That display check is not a claim that all inputs in those ranges were validated by the study.")
            source("Peterman et al. · Equations and accuracy, JAHA 2020", ResearchSources.estimateAccuracy)
        }.font(.caption).foregroundStyle(.secondary).padding(.top, 10)
    }
    private var fieldTests: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Fitness check: a test you perform").font(.title2.bold())
            Text("Fitness check guides three outdoor tests. EleRun times the attempt, asks for the protocol’s measurements, and calculates an estimate after review. A flat measured course is required; optional GPS is only a distance reference. The screen must stay open and the phone unlocked. An interrupted attempt does not create a result.")
            instruction("Rockport one-mile walk", "Walk a measured mile briskly without jogging and record pulse immediately at the finish. The Kline study included healthy adults aged 30–69 and repeated walks. EleRun uses the published relative VO₂max equation shown in the University of Houston lab manual. A single app attempt is less controlled than the study.")
            source("Kline et al. · Medicine & Science in Sports & Exercise, 1987", ResearchSources.rockport)
            instruction("BYU one-mile jog", "Jog one mile steadily, without walking breaks or racing. George and colleagues studied relatively fit adults aged 18–29. They required at least 8 minutes for men or 9 for women and a pulse no higher than 180 bpm. EleRun withholds an estimate outside those limits; they are not safe exercise targets.")
            source("George et al. · Brigham Young University, 1993", ResearchSources.byuJog)
            source("University of Houston · Equations and test instructions", ResearchSources.fieldTestGuide)
            instruction("Cooper 12-minute run/walk", "Cover distance for exactly 12 minutes on a measured course, with a helper watching the timer and finish position. This is a strenuous test for regular runners. The original study used 115 male Air Force personnel aged 17–52. EleRun limits its equation to the male study group aged 18–52 and withholds the lowest distances marked unreliable in the paper.")
            source("Cooper · JAMA, 1968", ResearchSources.cooper)
            source("The Cooper Institute · Test administration and safety", ResearchSources.cooperGuide)
            Text("Field tests use performance, but are still estimates. They are not guaranteed to be more accurate for an individual than a profile estimate. Conditions, timing, course length, medicines and pulse measurement can change the result. The saved record includes the protocol and raw inputs. Ordinary workouts do not produce a VO₂max result. These guided tests are not military qualification assessments.")
                .foregroundStyle(.secondary)
        }.font(.subheadline).runCard()
    }
    private var cardioAge: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What “cardio age” means").font(.title2.bold())
            Text("EleRun compares your aerobic fitness value with average VO₂max values for male or female age groups in the HUNT3 study. It shows the age whose study average is closest to your value, using a straight-line comparison between groups.")
            Text("This age comparison is EleRun’s display method. It is not a validated age equation from the study, your biological age, or the actual age of your heart. The app shows ≤25 or 75+ at the limits of its comparison.")
                .foregroundStyle(.secondary)
            Text("The study covered selected healthy adults in Norway, not everyone. A profile estimate adds uncertainty before this age comparison is made, so do not treat a one-year difference as a precise health change.")
                .foregroundStyle(.secondary)
            DisclosureGroup("Reference values used by EleRun") { referenceTable.padding(.top, 12) }
            source("Loe et al. · HUNT3 reference data, PLOS ONE 2013", ResearchSources.huntReference)
        }.font(.subheadline).runCard()
    }
    private var referenceTable: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Average VO₂max · mL/kg/min (rounded)").font(.caption.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow { Text("Age group"); Text("Female"); Text("Male") }.bold()
                GridRow { Text("20–29"); Text("43"); Text("54") }
                GridRow { Text("30–39"); Text("40"); Text("49") }
                GridRow { Text("40–49"); Text("38"); Text("47") }
                GridRow { Text("50–59"); Text("34"); Text("43") }
                GridRow { Text("60–69"); Text("31"); Text("39") }
                GridRow { Text("70+"); Text("28"); Text("35") }
            }.font(.caption.monospacedDigit())
            Text("EleRun assigns the group averages to ages 25, 35, 45, 55, 65 and 75. The open-ended 70+ group is represented by 75.").font(.caption)
        }.foregroundStyle(.secondary).accessibilityElement(children: .combine)
    }
    private var limitations: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What the numbers cannot tell you").font(.title2.bold())
            Text("Saving a workout does not automatically improve your fitness estimate. Profile edits can change the calculation without showing a real change in fitness. Profile estimates do not create test results, result trends or fitness celebrations.")
            Text("Research from Ball State University and colleagues found substantial error when prediction equations were used to track an individual’s fitness changes. Compare repeat tests taken with the same method; even test and wearable results have uncertainty.")
            source("Peterman et al. · Journal of the American Heart Association, 2020", ResearchSources.estimateAccuracy)
            Text("EleRun does not diagnose disease or decide whether exercise is safe for you. Its check-in can suggest an easier session or stop a recommendation, but it cannot assess symptoms. Its seven-beat resting-pulse rule is an app precaution, not a medical cutoff. Ask a qualified health professional about symptoms, health conditions or medicines that affect exercise.")
                .foregroundStyle(.secondary)
            Text("These sources describe public guidance and research. They do not endorse EleRun, and EleRun has not been clinically validated.")
                .font(.caption).foregroundStyle(.secondary)
        }.font(.subheadline).runCard()
    }
    private func instruction(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline)
            Text(detail).foregroundStyle(.secondary)
        }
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
