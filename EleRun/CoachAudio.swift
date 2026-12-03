import AVFoundation

/// A small offline presence lift for the original recordings, without changing their voice.
/// Decode off the main actor; gentle peak protection keeps the output inside PCM headroom.
enum CoachAudio {
    nonisolated static func enhancedRecording(at url: URL) throws -> Data {
        let source = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = source.processingFormat
        guard source.length > 0, source.length <= AVAudioFramePosition(format.sampleRate * 60),
              format.channelCount > 0, format.channelCount <= 2,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(source.length)) else {
            throw NSError(domain: "EleRunCoachAudio", code: 1)
        }
        try source.read(into: buffer)
        guard let channels = buffer.floatChannelData else { throw NSError(domain: "EleRunCoachAudio", code: 2) }
        let channelCount = Int(format.channelCount)
        let frameCount = Int(buffer.frameLength)
        var pcm = Data(capacity: frameCount * channelCount * 2)
        for frame in 0..<frameCount {
            for channel in 0..<channelCount {
                let raw = Double(channels[channel][frame])
                let input = raw.isFinite ? min(1, max(-1, raw)) : 0
                // About two dB of lift for quieter speech, tapering smoothly at the peaks.
                let lifted = input * 1.26 / (1 + 0.26 * abs(input))
                var sample = Int16((lifted * 0.98 * Double(Int16.max)).rounded()).littleEndian
                withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
            }
        }
        let rate = UInt32(format.sampleRate.rounded())
        let channels16 = UInt16(channelCount)
        var data = Data("RIFF".utf8)
        append(UInt32(36 + pcm.count), to: &data)
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data)
        append(channels16, to: &data)
        append(rate, to: &data)
        append(rate * UInt32(channelCount * 2), to: &data)
        append(UInt16(channelCount * 2), to: &data)
        append(UInt16(16), to: &data)
        data.append(Data("data".utf8))
        append(UInt32(pcm.count), to: &data)
        data.append(pcm)
        return data
    }

    nonisolated private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
}
