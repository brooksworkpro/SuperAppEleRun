import SwiftUI

extension CoachMoment {
    func recording(_ voice: CoachVoice) -> URL? {
        CoachRecordingLibrary.recordingURL(named: "moment_" + rawValue, coach: voice)
    }
}


/// Spoken notes are user-initiated and never talk over an active workout.
struct CoachNote: View {
    let moment: CoachMoment
    @Environment(EleRunStore.self) private var store
    @State private var speaker = VoiceCoach()
    @State private var failed = false

    var body: some View {
        let options = store.workoutOptions
        let voice = options.selectedCoach
        VStack(alignment: .leading, spacing: Space.x8) {
            Label(voice.name, systemImage: "waveform").font(RunType.headline).foregroundStyle(RunStyle.accentText)
            Text(moment.transcript(for: voice)).font(RunType.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if let url = moment.recording(voice), options.voice, store.state.activeSession == nil {
                Button {
                    failed = false
                    speaker.onFailure = { _ in failed = true }
                    speaker.begin(options)
                    speaker.playNote(url)
                } label: { Label("Play coach note", systemImage: "play.fill").frame(minHeight: 44) }
                if failed { Text("Couldn’t play this note.").font(RunType.footnote) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDisappear { speaker.stop() }
        .onChange(of: store.state.activeSession?.id) { _, _ in speaker.stop() }
    }
}
