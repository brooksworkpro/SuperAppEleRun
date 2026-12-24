import SwiftUI

struct OfflineStartScreen: View {
    private let offline = OfflineRun.shared
    @Environment(\.scenePhase) private var phase
    @State private var quickStart = false
    @State private var history = false
    @ScaledMetric(relativeTo: .headline) private var markHeight = 15

    var body: some View {
        ScrollView {
            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    SprintMark(height: markHeight)
                    Text("EleRun").font(.headline).foregroundStyle(WatchTheme.emberText)
                }
                if offline.blocked {
                    Text("Review your active workout or readiness on iPhone.").font(.footnote)
                } else if !offline.subscribed {
                    Text(OfflineRun.subscribeText).font(.footnote)
                } else {
                    Button("Quick workout") { quickStart = true }.tint(WatchTheme.ember)
                }
                // Not the timeline's date: that's the start of the minute, before a plan sent just now.
                TimelineView(.everyMinute) { _ in
                    if !offline.blocked, let plan = offline.prepared, plan.isUsable(at: .now),
                       offline.allowed(plan) {
                        Text(plan.title).font(.headline)
                        Text("\(Int(plan.duration / 60)) min · \(plan.outdoor ? "Outdoor GPS" : "Indoor")")
                            .font(.footnote)
                        Button("Start on Watch") { Task { await offline.start() } }
                            .disabled(offline.starting).tint(WatchTheme.ember)
                        Text(plan.clips.isEmpty ? "Voice off" : "Coach ready · Connect your headphones")
                            .font(.footnote).foregroundStyle(WatchTheme.secondaryText)
                    } else if offline.subscribed {
                        Text("Start a workout or fitness check on iPhone. To go without your phone, choose Send to Apple Watch before you leave.")
                            .font(.footnote).foregroundStyle(WatchTheme.secondaryText)
                    }
                }
                if !offline.localFiles.isEmpty {
                    Button("Watch history") { history = true }
                }
                if let message = offline.message { Text(message).font(.footnote) }
                if offline.pending > 0 {
                    Text("\(offline.pending) waiting to sync").font(.footnote)
                    Button("Retry sync") { offline.sync() }
                }
            }.multilineTextAlignment(.center)
        }
        .sheet(isPresented: $quickStart) { NavigationStack { QuickWorkoutScreen() } }
        .sheet(isPresented: $history) { WatchHistoryScreen() }
        .onChange(of: phase, initial: true) { _, current in if current == .active { offline.sync() } }
    }
}

struct OfflineWorkoutScreen: View {
    private let offline = OfflineRun.shared
    @State private var discard = false
    @State private var rating = false

    var body: some View {
        if let run = offline.run {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    let phase = run.plan.phase(at: run.elapsed)
                    if let phase {
                        let step = run.plan.steps[phase.index]
                        Text(step.title).font(.headline).foregroundStyle(WatchTheme.text(step.style))
                        Text(clock(phase.left.rounded(.up))).font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                            .accessibilityLabel("Time left \(clock(phase.left.rounded(.up)))")
                        ProgressView(value: run.elapsed / run.plan.duration).tint(WatchTheme.dot(step.style))
                        if phase.index + 1 < run.plan.steps.count {
                            Text("Next · \(run.plan.steps[phase.index + 1].title)").font(.caption)
                        }
                    } else { Text("Workout complete").font(.headline).foregroundStyle(WatchTheme.positive) }
                    if let reading = run.readings.last, abs(reading.date.timeIntervalSinceNow) <= 30 {
                        Label("\(Int(reading.bpm.rounded())) bpm", systemImage: "heart.fill")
                            .foregroundStyle(WatchTheme.emberText).monospacedDigit()
                    }
                    Text("\(clock(run.elapsed)) elapsed").font(.footnote).monospacedDigit()
                    if run.plan.outdoor {
                        let unit = run.plan.imperial ? "mi" : "km"
                        let distance = run.distance / (run.plan.imperial ? 1609.344 : 1000)
                        Text("\(distance.formatted(.number.precision(.fractionLength(2)))) \(unit)")
                            .font(.headline).monospacedDigit()
                        if run.distance >= 50, run.gaps == 0 {
                            Text("\(clock((run.elapsed / distance).rounded())) /\(unit) avg").font(.footnote)
                        }
                        if let note = offline.gpsNote { Text(note).font(.footnote) }
                    }
                    if let note = offline.audioNote { Text(note).font(.footnote) }
                    if let note = offline.message { Text(note).font(.footnote) }
                    if !offline.interrupted, phase != nil {
                        let paused = run.clock.current != nil
                        if run.clock.current?.automatic == true { Text("Auto-paused").font(.footnote) }
                        Button(paused ? "Resume" : "Pause") { offline.setPaused(!paused) }.tint(WatchTheme.ember)
                        if offline.hasVoice {
                            Button(offline.muted ? "Resume voice" : "Mute coach") {
                                offline.muted.toggle()
                                if offline.muted { offline.releaseAudio() }
                            }
                        }
                    }
                    if run.clock.current != nil || offline.interrupted || phase == nil {
                        Button("Finish & save") {
                            if run.plan.quickStart { finish() } else { rating = true }
                        }
                            .tint(WatchTheme.positive).disabled(run.elapsed < 1)
                        Button("Discard", role: .destructive) { discard = true }
                    }
                    if run.plan.quickStart, let gain = run.expedition?.liveGain {
                        Text("Est. climb · \(ExpeditionPeak.format(gain, imperial: run.plan.imperial))").font(.footnote)
                    } else if !run.plan.quickStart, let climb = run.expedition, let peak = climb.peak {
                        WatchExpeditionCard(peak: peak, expedition: climb).equatable()
                    }
                }
                .disabled(offline.saving)
                .confirmationDialog("How did the session feel?", isPresented: $rating, titleVisibility: .visible) {
                    ForEach(WorkoutFeeling.allCases) { feeling in
                        Button(feeling.title) { finish(feeling) }
                    }
                    Button("Skip") { finish() }
                } message: {
                    let intervals = run.plan.steps.contains { $0.style == .hard }
                    Text((intervals ? "The efforts are meant to feel hard. Choose Hard or Too much only if the session felt harder than that. " : "")
                         + "Skipping counts as Just right.")
                }
            }
            .confirmationDialog("Discard this workout?", isPresented: $discard) {
                Button("Discard workout", role: .destructive) { Task { await offline.finish(discard: true) } }
                Button("Keep workout", role: .cancel) {}
            }
        }
    }
    private func finish(_ feeling: WorkoutFeeling? = nil) {
        Task { await offline.finish(discard: false, feeling: feeling) }
    }
    private func clock(_ value: Double) -> String {
        let s = Int(max(0, min(value, 9_999_999)))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }
}
