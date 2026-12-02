import AVFoundation
import AudioToolbox
import UIKit

/// One soft, single-pitch lead-in, played only before a coach recording.
@MainActor
final class WorkoutAlerts {
    private var player: AVAudioPlayer?
    private let impact = UIImpactFeedbackGenerator(style: .heavy)

    func play() throws -> TimeInterval {
        player?.stop()
        let next = try AVAudioPlayer(data: Self.wave())
        next.volume = 1
        player = next
        guard next.prepareToPlay(), next.play() else {
            throw NSError(domain: "EleRunAudio", code: 1)
        }
        return next.duration
    }

    func vibrate() {
        if UIApplication.shared.applicationState == .active {
            impact.prepare()
            impact.impactOccurred(intensity: 1)
        } else {
            // iOS may suppress vibration while locked.
            AudioServicesPlayAlertSound(kSystemSoundID_Vibrate)
        }
    }

    func stop() { player?.stop(); player = nil }

    private static func wave() -> Data {
        let sampleRate = 44_100
        let duration = 0.22
        let frequency = 660.0
        let count = Int(Double(sampleRate) * duration)
        var pcm = Data(capacity: count * 2)
        for index in 0..<count {
            let time = Double(index) / Double(sampleRate)
            let attack = min(1, time / 0.012)
            let release = min(1, max(0, (duration - time) / 0.04))
            let envelope = attack * release * exp(-7 * time)
            var sample = Int16(sin(2 * .pi * frequency * time) * envelope * 12_000).littleEndian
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
