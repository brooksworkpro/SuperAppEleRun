import Foundation
import Testing
@testable import EleRun

/// The recordings in the app: all eight coaches complete, every file playable, nothing left over.
@Suite("Coach recordings")
struct CoachRecordingTests {
    private struct Library: Decodable {
        struct Voice: Decodable { struct Line: Decodable { let id: String }; let recordings: [Line] }
        let voices: [String: Voice]
    }
    private static func listed() throws -> Set<String> {
        let url = try #require(Bundle.main.url(forResource: "CoachLibrary", withExtension: "json")
            ?? Bundle.main.url(forResource: "CoachLibrary", withExtension: "json", subdirectory: "Resources"))
        let library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: url))
        var names = Set(library.voices.flatMap { voice, lines in lines.recordings.map { "\(voice)_\($0.id).mp3" } })
        for voice in CoachVoice.allCases {
            let optional = CoachMoment.allCases.map { "moment_" + $0.rawValue } + CoachMemory.openingNames
            for name in optional {
                if let url = CoachRecordingLibrary.recordingURL(named: name, coach: voice) {
                    names.insert("\(voice.rawValue)_\(name).mp3")
                    let audio = try CoachAudio.enhancedRecording(at: url, coach: voice)
                    #expect((0.4...20).contains(Double(audio.count - 44) / 2 / 44_100))
                }
            }
        }
        return names
    }

    @Test func allEightCoachesAreAvailable() {
        #expect(CoachVoice.allCases.count == 8)
        #expect(CoachRecordingLibrary.availableVoices == CoachVoice.allCases)
    }

    @Test func theAppHoldsExactlyTheListedRecordings() throws {
        let folders = [nil, "Voice", "Resources/Voice"]
        let bundled = folders.flatMap { Bundle.main.urls(forResourcesWithExtension: "mp3", subdirectory: $0) ?? [] }
        #expect(try Set(bundled.map(\.lastPathComponent)) == Self.listed())
    }

    /// Through the same decoder as a workout: 16-bit mono at 44.1 kHz, 0.4 to 20 seconds long.
    @Test(arguments: CoachVoice.allCases)
    func everyRecordingPlays(coach: CoachVoice) throws {
        let names = try Self.listed().filter { $0.hasPrefix("\(coach.rawValue)_v3_") }
        #expect(names.count > 380)
        var unplayable: [String] = []
        for name in names {
            let id = String(name.dropFirst(coach.rawValue.count + 1).dropLast(4))
            guard let url = CoachRecordingLibrary.recordingURL(named: id, coach: coach),
                  let audio = try? CoachAudio.enhancedRecording(at: url, coach: coach),
                  (0.4...20).contains(Double(audio.count - 44) / 2 / 44_100) else { unplayable.append(name); continue }
        }
        #expect(unplayable == [])
    }
}
