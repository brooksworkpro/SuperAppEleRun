import AVFoundation
import AudioToolbox
import UIKit

/// An owned, audible two-note cue; it does not depend on a system UI sound ID.
@MainActor
final class WorkoutAlerts {
    private var player: AVAudioPlayer?
    private let impact = UIImpactFeedbackGenerator(style: .heavy)

    func play() throws {
        player?.stop()
        player = try AVAudioPlayer(data: Self.wave())
        player?.volume = 1
        player?.prepareToPlay()
        guard player?.play() == true else {
            throw NSError(domain: "EleRunAudio", code: 1)
        }
        if UIApplication.shared.applicationState == .active {
            impact.prepare()
            impact.impactOccurred(intensity: 1)
        } else {
            // iOS may suppress vibration while locked; the audible cue remains primary.
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
        }
    }
    func stop() { player?.stop(); player = nil }

    private static func wave() -> Data {
        let sampleRate = 44_100
        let duration = 0.34
        let count = Int(Double(sampleRate) * duration)
        var pcm = Data(capacity: count * 2)
        for index in 0..<count {
            let time = Double(index) / Double(sampleRate)
            let local = time < 0.16 ? time : time - 0.18
            let audible = time < 0.16 || time >= 0.18
            let envelope = audible ? min(1, max(0, local / 0.008)) * min(1, max(0, (0.16 - local) / 0.025)) : 0
            let frequency = time < 0.16 ? 880.0 : 1320.0
            var sample = Int16(sin(2 * .pi * frequency * local) * envelope * 22_000).littleEndian
            withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
        }
        var data = Data("RIFF".utf8)
        append(UInt32(36 + pcm.count), to: &data)
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data)
        append(UInt16(1), to: &data)
        append(UInt32(sampleRate), to: &data)
        append(UInt32(sampleRate * 2), to: &data)
        append(UInt16(2), to: &data)
        append(UInt16(16), to: &data)
        data.append(Data("data".utf8))
        append(UInt32(pcm.count), to: &data)
        data.append(pcm)
        return data
    }
    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
}
