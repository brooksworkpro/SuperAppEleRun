import SwiftUI

/// This path needs neither a phone nor a downloaded plan. It is a free session
/// and cannot advance a prescribed training stage.
struct QuickWorkoutScreen: View {
    private let offline = OfflineRun.shared
    @State private var walk = true
    @State private var outdoor = true
    @State private var minutes = 20
    @State private var voice = false
    @State private var automatic = true
    @State private var sync = true
    @AppStorage("Watch.imperial") private var imperial = Locale.current.measurementSystem == .us
    @AppStorage("Watch.taps") private var taps = true

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text("Quick workout").font(.headline)
                Picker("Activity", selection: $walk) {
                    Text("Walk").tag(true)
                    Text("Run").tag(false)
                }.pickerStyle(.navigationLink)
                Picker("Duration", selection: $minutes) {
                    ForEach([5,10,15,20,25,30,40,45,60,75,90,120], id: \.self) { n in Text("\(n) min").tag(n) }
                }.pickerStyle(.navigationLink)
                Toggle("Outdoor GPS", isOn: $outdoor)
                if outdoor {
                    Toggle("Auto-pause", isOn: $automatic)
                    Toggle("Miles and feet", isOn: $imperial)
                }
                Toggle("Voice · Sarah", isOn: $voice)
                if voice { Text("Connect headphones for start and finish cues.").font(.footnote) }
                if offline.haptics { Toggle("Wrist taps", isOn: $taps) }
                if offline.owner != nil { Toggle("Sync to iPhone", isOn: $sync) }
                Text(sync && offline.owner != nil ? "Saves to EleRun when your iPhone reconnects." : "Saves in Watch history only.")
                    .font(.footnote).foregroundStyle(WatchTheme.secondaryText)
                if let message = offline.message { Text(message).font(.footnote) }
                Button("Start \(walk ? "walk" : "run")") {
                    let plan = makePlan()
                    Task { await offline.start(quick: plan) }
                }.tint(WatchTheme.ember).disabled(offline.starting || offline.blocked)
            }.font(.footnote)
        }
    }

    private func makePlan() -> OfflinePlan {
        var clips: [String: Data] = [:]
        if voice {
            let files = ["jog": "5cd2f723d31a06da6fcded07", "easy": "80a57cc4188755afddc40c5c", "done": "92b3a2729992c7c3edc87c33"]
            for (cue, id) in files {
                if let file = Bundle.main.url(forResource: "sarah_v3_" + id, withExtension: "mp3") {
                    clips[cue] = try? Data(contentsOf: file)
                }
            }
        }
        let title = walk ? "Walk" : "Run"
        return OfflinePlan(id: UUID(), owner: sync ? offline.owner : nil, created: .now, title: title,
            steps: [.init(title: title, seconds: Double(minutes * 60), style: walk ? .walk : .jog)],
            original: Data(), outdoor: outdoor, walking: walk, autoPause: automatic && outdoor,
            haptics: taps && offline.haptics, imperial: imperial, priorGain: 0, volume: 1, clips: clips)
    }
}

struct WatchHistoryScreen: View {
    private let offline = OfflineRun.shared
    var body: some View {
        NavigationStack {
            List(offline.localFiles, id: \.self) { url in
                let time = Double(url.lastPathComponent.split(separator: "-").first ?? "") ?? 0
                NavigationLink(Date(timeIntervalSince1970: time).formatted(date: .abbreviated, time: .shortened)) {
                    WatchHistoryDetail(file: url)
                }
            }.navigationTitle("Watch history")
        }
    }
}

private struct WatchHistoryDetail: View {
    let file: URL
    @State private var run: OfflineRecording?
    @State private var deleting = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            if let run {
                VStack(spacing: 9) {
                    Text(run.plan.title).font(.headline)
                    Text(Duration.seconds(run.elapsed.rounded()).formatted(.time(pattern: .hourMinuteSecond)))
                        .font(.title2.bold()).monospacedDigit()
                    if run.plan.outdoor {
                        let distance = run.distance / (run.plan.imperial ? 1609.344 : 1000)
                        Text("\(distance.formatted(.number.precision(.fractionLength(2)))) \(run.plan.imperial ? "mi" : "km")")
                        if let gain = run.expedition?.liveGain {
                            Text("\(ExpeditionPeak.format(gain, imperial: run.plan.imperial)) climbed")
                        }
                    }
                    if !run.readings.isEmpty {
                        let average = run.readings.reduce(0.0) { $0 + $1.bpm } / Double(run.readings.count)
                        Text("\(Int(average.rounded())) bpm · \(run.readings.count) readings")
                    }
                    Button("Delete", role: .destructive) { deleting = true }
                }
            } else { Text("Loading workout…") }
        }
        .task {
            let url = file
            run = await Task.detached { try? JSONDecoder().decode(OfflineRecording.self, from: Data(contentsOf: url)) }.value
        }
        .confirmationDialog("Delete this Watch workout?", isPresented: $deleting) {
            Button("Delete", role: .destructive) { OfflineRun.shared.deleteLocal(file); dismiss() }
        }
    }
}
