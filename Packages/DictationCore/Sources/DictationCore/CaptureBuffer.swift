import Foundation

/// Collects audio as it arrives and hands it over in one piece.
///
/// Lasts as long as the recording, even if the device behind it changes or goes away for a while.
/// Missing stretches become silence, so what follows keeps its place in time.
final class CaptureBuffer: @unchecked Sendable {
    /// Audio arrives in uneven bursts, so only a longer gap than this counts as missing.
    static let maxGap: TimeInterval = 0.5

    private let lock = NSLock()
    private var samples: [Float] = []
    private var sampleRate: Double = 48_000
    /// Audio from before the sample rate changed.
    private var earlier: [RecordedAudio] = []
    /// When the audio collected so far ends; nil until the clock starts.
    private var end: TimeInterval?

    /// Begins a new recording.
    /// - Parameter time: when it starts. If nil, it starts with the first audio to arrive.
    func start(sampleRate: Double, at time: TimeInterval?) {
        lock.withLock {
            samples.removeAll(keepingCapacity: true)
            samples.reserveCapacity(Int(sampleRate) * 30)
            earlier = []
            self.sampleRate = sampleRate
            end = time
        }
    }

    /// Carries on with a different device.
    func resume(sampleRate: Double) {
        lock.withLock {
            guard sampleRate != self.sampleRate else { return }
            if !samples.isEmpty { earlier.append(RecordedAudio(samples: samples, sampleRate: self.sampleRate)) }
            samples = []
            self.sampleRate = sampleRate
        }
    }

    /// - Parameter time: now, when the last of `new` was recorded.
    func append(_ new: [Float], at time: TimeInterval) {
        lock.withLock {
            let duration = Double(new.count) / sampleRate
            var newEnd = (end ?? time - duration) + duration
            let gap = time - newEnd
            if gap > Self.maxGap {
                samples.append(contentsOf: repeatElement(0, count: Int(gap * sampleRate)))
                newEnd = time
            }
            samples.append(contentsOf: new)
            end = newEnd
        }
    }

    /// Returns everything since the last `drain()` and clears it.
    func drain() -> RecordedAudio {
        let (pieces, latest) = lock.withLock {
            defer {
                earlier = []
                samples.removeAll(keepingCapacity: true)
            }
            return (earlier, RecordedAudio(samples: samples, sampleRate: sampleRate))
        }
        return pieces.isEmpty ? latest : .joined(pieces + [latest])
    }
}
