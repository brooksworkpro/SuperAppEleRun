import AVFoundation

/// Offline tone correction followed by one clean, peak-safe gain for the whole clip.
/// Decoding and DSP stay off the main actor; timing and the original files are unchanged.
enum CoachAudio {
    nonisolated static func enhancedRecording(at url: URL, coach: CoachVoice) throws -> Data {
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
        let correctOlivia = coach == .olivia || coach == .oliviaSpanish
        var samples = [Double](repeating: 0, count: frameCount * channelCount)
        var peak = 0.0
        for channel in 0..<channelCount {
            var low = Shelf(sampleRate: format.sampleRate, frequency: 250, decibels: 6, high: false)
            var high = Shelf(sampleRate: format.sampleRate, frequency: 4_000, decibels: 8, high: true)
            for frame in 0..<frameCount {
                let raw = Double(channels[channel][frame])
                var sample = raw.isFinite ? raw : 0
                if correctOlivia { sample = high.process(low.process(sample)) }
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

    /// RBJ Audio EQ Cookbook shelf, slope S = 1, transposed direct form II.
    private struct Shelf {
        let b0: Double, b1: Double, b2: Double, a1: Double, a2: Double
        var z1 = 0.0, z2 = 0.0

        init(sampleRate: Double, frequency: Double, decibels: Double, high: Bool) {
            let a = pow(10.0, decibels / 40)
            let w = 2 * Double.pi * frequency / sampleRate
            let c = cos(w)
            let beta = 2 * sqrt(a) * sin(w) / 2 * sqrt(2.0)
            let p = a + 1, m = a - 1
            let denominator = high ? p - m * c + beta : p + m * c + beta
            b0 = a * (high ? p + m * c + beta : p - m * c + beta) / denominator
            b1 = (high ? -2 * a * (m + p * c) : 2 * a * (m - p * c)) / denominator
            b2 = a * (high ? p + m * c - beta : p - m * c - beta) / denominator
            a1 = (high ? 2 * (m - p * c) : -2 * (m + p * c)) / denominator
            a2 = (high ? p - m * c - beta : p + m * c - beta) / denominator
        }

        mutating func process(_ input: Double) -> Double {
            let output = b0 * input + z1
            z1 = b1 * input - a1 * output + z2
            z2 = b2 * input - a2 * output
            return output
        }
    }

    nonisolated private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
}
