import FluidAudio
import Foundation

public extension RecordedAudio {
    /// Mixes two recordings (e.g. mic + computer audio) into one 16 kHz clip.
    /// The shorter one is padded with silence; the result is clamped to -1...1.
    static func mixed(_ a: RecordedAudio, _ b: RecordedAudio) throws -> RecordedAudio {
        let x = try a.resampled16k(), y = try b.resampled16k()
        var out = [Float](repeating: 0, count: max(x.count, y.count))
        for i in 0..<x.count { out[i] += x[i] }
        for i in 0..<y.count { out[i] += y[i] }
        for i in 0..<out.count { out[i] = min(1, max(-1, out[i])) }
        return RecordedAudio(samples: out, sampleRate: 16_000)
    }

    private func resampled16k() throws -> [Float] {
        guard !samples.isEmpty, sampleRate > 0 else { return [] }
        return sampleRate == 16_000 ? samples : try AudioConverter().resample(samples, from: sampleRate)
    }
}
