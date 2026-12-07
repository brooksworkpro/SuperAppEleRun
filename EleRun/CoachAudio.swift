import AVFoundation

/// One constant, peak-safe gain for the whole clip; no coach-specific filtering.
/// Decoding stays off the main actor; timing and the original files are unchanged.
enum CoachAudio {
    nonisolated static func enhancedRecording(at url: URL, coach _: CoachVoice) throws -> Data {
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
        var samples = [Double](repeating: 0, count: frameCount * channelCount)
        var peak = 0.0
        for channel in 0..<channelCount {
            for frame in 0..<frameCount {
                let raw = Double(channels[channel][frame])
                let sample = raw.isFinite ? raw : 0
                guard sample.isFinite else { throw NSError(domain: "EleRunCoachAudio", code: 3) }
                samples[frame * channelCount + channel] = sample
                peak = max(peak, abs(sample))
            }
        }
        // One constant multiplier: no soft clip, limiter, saturation or sample clamping.
        let ceiling = pow(10.0, -0.3 / 20)
        let gain = peak > 0 ? min(1.26, ceiling / peak) : 1.26
        var pcm = Data(capacity: samples.count * 2)
        for input in samples {
            var sample = Int16((input * gain * Double(Int16.max)).rounded()).littleEndian
            withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
        }
        let rate = UInt32(format.sampleRate.rounded())
        var data = Data("RIFF".utf8)
        append(UInt32(36 + pcm.count), to: &data)
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data)
        append(UInt16(channelCount), to: &data)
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
