import Foundation

/// Offline recordings indexed by each coach's own approved script.
/// Deliberately never falls back to the retired shared or original recordings.
enum CoachRecordingLibrary {
    private struct Manifest: Decodable, Sendable {
        let version: Int
        let voices: [String: Library]
    }

    private struct Library: Decodable, Sendable {
        let recordings: [Recording]
        let cues: [String: [String]]
    }

    private struct Recording: Decodable, Sendable {
        let id: String
        let text: String
    }

    private static let libraries: [String: Library] = {
        let bundle = Bundle.main
        guard let url = bundle.url(forResource: "CoachLibrary", withExtension: "json")
            ?? bundle.url(forResource: "CoachLibrary", withExtension: "json", subdirectory: "Resources") else {
            NSLog("EleRun coach manifest is missing.")
            return [:]
        }
        do {
            let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url))
            guard manifest.version == 3,
                  Set(manifest.voices.keys) == Set(CoachVoice.allCases.map(\.rawValue)),
                  manifest.voices.values.allSatisfy(valid) else {
                NSLog("EleRun per-coach manifest is invalid.")
                return [:]
            }
            return manifest.voices
        } catch {
            NSLog("EleRun could not decode the bundled coach manifest: %@", String(describing: error))
            return [:]
        }
    }()

    private static func valid(_ library: Library) -> Bool {
        let ids = Set(library.recordings.map(\.id))
        guard !ids.isEmpty, ids.count == library.recordings.count,
              Set(library.cues.keys) == Set(CoachCue.allCases.map(\.rawValue)),
              library.recordings.allSatisfy({ recording in
                  !recording.text.isEmpty && recording.id.range(of: "^v3_[a-f0-9]{24}$", options: .regularExpression) != nil
              }) else { return false }
        return library.cues.values.allSatisfy { names in
            !names.isEmpty && Set(names).count == names.count && Set(names).isSubset(of: ids)
        }
    }

    // Offer only complete offline coaches, not a sample-only voice that would
    // go silent during a workout. Bundle contents are immutable for this run.
    static let availableVoices: [CoachVoice] = CoachVoice.allCases.filter { coach in
        guard let library = libraries[coach.rawValue],
              let samples = library.cues[CoachCue.sample.rawValue], !samples.isEmpty else { return false }
        return library.recordings.allSatisfy { recordingURL(named: $0.id, coach: coach) != nil }
    }

    static func recordingURL(named name: String, coach: CoachVoice) -> URL? {
        let resource = "\(coach.rawValue)_\(name)"
        return Bundle.main.url(forResource: resource, withExtension: "mp3", subdirectory: "Voice")
            ?? Bundle.main.url(forResource: resource, withExtension: "mp3")
            ?? Bundle.main.url(forResource: resource, withExtension: "mp3", subdirectory: "Resources/Voice")
    }

    static func recordingNames(for cue: CoachCue, coach: CoachVoice) -> [String] {
        libraries[coach.rawValue]?.cues[cue.rawValue] ?? []
    }
}
