import Foundation

/// Bundled, prerecorded speech only. The production manifest is the source of
/// truth for the expanded library; no network or voice service is used in-app.
enum CoachRecordingLibrary {
    private struct Manifest: Decodable, Sendable {
        let version: Int
        let lines: [Line]
    }

    private struct Line: Decodable, Sendable {
        let id: String
        let cue: String
    }

    private static let namesByCue: [String: [String]] = {
        let bundle = Bundle.main
        guard let url = bundle.url(forResource: "CoachLibrary", withExtension: "json")
            ?? bundle.url(forResource: "CoachLibrary", withExtension: "json", subdirectory: "Resources") else {
            NSLog("EleRun expanded coach manifest is missing; using original recordings.")
            return [:]
        }
        do {
            let data = try Data(contentsOf: url)
            let manifest = try JSONDecoder().decode(Manifest.self, from: data)
            guard manifest.version == 2, manifest.lines.count == 450,
                  Set(manifest.lines.map(\.id)).count == manifest.lines.count,
                  manifest.lines.allSatisfy({ $0.id.range(of: "^v2_[a-z_]+_[0-9]{3}$", options: .regularExpression) != nil }) else {
                NSLog("EleRun expanded coach manifest is invalid; using original recordings.")
                return [:]
            }
            return Dictionary(grouping: manifest.lines, by: \.cue).mapValues { $0.map(\.id) }
        } catch {
            NSLog("EleRun could not decode the bundled coach manifest: %@", String(describing: error))
            return [:]
        }
    }()

    static func recordingNames(for cue: CoachCue) -> [String] {
        // Both walking-transition cues use the same context-safe recovery pool.
        let category = cue == .walkEarned ? CoachCue.walk.rawValue : cue.rawValue
        return namesByCue[category] ?? []
    }
}
