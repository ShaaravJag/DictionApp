import Foundation

/// A piece of one audio stream, cut at a pause, with where it starts in the meeting.
public struct SpeechSegment: Sendable {
    public let audio: RecordedAudio
    /// Seconds from the start of the stream.
    public let start: TimeInterval

    public var end: TimeInterval { start + audio.duration }
}

/// Cuts a continuous audio stream into utterance-sized segments at pauses, using loudness.
///
/// Feed it audio as it arrives; it hands back finished segments. Long stretches of silence
/// are discarded (only a little lead-in is kept), so memory stays small however long it runs.
public struct SpeechSegmenter: Sendable {
    public struct Config: Sendable {
        /// RMS above this counts as sound (speech is roughly 0.01...0.3).
        public var threshold: Float = 0.008
        /// Cut after this much quiet, once the segment is at least `minLength` long.
        public var pause: TimeInterval = 0.6
        public var minLength: TimeInterval = 1.5
        /// Cut after this much quiet whatever the length ("Yeah." then silence).
        public var longPause: TimeInterval = 1.5
        /// Never let a segment grow past this; cut at the most recent short pause if possible.
        public var maxLength: TimeInterval = 30
        /// Drop segments with less sound than this (a cough, a click).
        public var minSound: TimeInterval = 0.25
        /// Quiet audio kept before the first sound so the first word isn't clipped.
        public var leadIn: TimeInterval = 0.3

        public init() {}
    }

    public let config: Config
    private var sampleRate: Double = 0
    private var buffer: [Float] = []
    /// Absolute sample index of `buffer[0]` in the stream.
    private var bufferStart = 0
    /// How much of `buffer` has been analyzed (whole frames only).
    private var processed = 0
    private var soundFrames = 0
    private var silentRun = 0
    /// Buffer index just after the most recent short pause (a good place for a forced cut).
    private var lastPause: Int?

    public init(config: Config = Config()) {
        self.config = config
    }

    private var frameLength: Int { max(1, Int(sampleRate * 0.02)) }
    private func frames(_ seconds: TimeInterval) -> Int { Int((seconds / 0.02).rounded(.up)) }
    private func samples(_ seconds: TimeInterval) -> Int { Int(seconds * sampleRate) }

    /// Adds audio and returns any segments that are now complete.
    public mutating func append(_ audio: RecordedAudio) -> [SpeechSegment] {
        guard !audio.samples.isEmpty, audio.sampleRate > 0 else { return [] }
        var out: [SpeechSegment] = []
        if sampleRate != audio.sampleRate {
            // Device changed mid-stream (e.g. AirPods connected): finish what we have, restart timing.
            if sampleRate > 0 {
                out += flush()
                bufferStart = Int(Double(bufferStart) / sampleRate * audio.sampleRate)
            }
            sampleRate = audio.sampleRate
        }
        buffer.append(contentsOf: audio.samples)

        let frame = frameLength
        while processed + frame <= buffer.count {
            var sumSquares: Float = 0
            for i in processed..<(processed + frame) { sumSquares += buffer[i] * buffer[i] }
            let loud = (sumSquares / Float(frame)).squareRoot() > config.threshold
            processed += frame

            if loud {
                soundFrames += 1
                silentRun = 0
            } else {
                silentRun += 1
                if soundFrames > 0, silentRun == frames(0.2) { lastPause = processed }
            }

            if soundFrames == 0 {
                // Nothing said yet: keep only a short lead-in of the quiet.
                let keep = samples(config.leadIn)
                if processed > keep {
                    let drop = processed - keep
                    buffer.removeFirst(drop)
                    bufferStart += drop
                    processed -= drop
                }
                continue
            }

            let length = Double(processed) / sampleRate
            let quiet = Double(silentRun * frame) / sampleRate
            if (quiet >= config.pause && length >= config.minLength) || quiet >= config.longPause {
                if let segment = cut(at: processed) { out.append(segment) }
            } else if length >= config.maxLength {
                let at = lastPause.flatMap { $0 > samples(config.maxLength / 3) ? $0 : nil } ?? processed
                if let segment = cut(at: at) { out.append(segment) }
            }
        }
        return out
    }

    /// Returns whatever is left as a final segment (call when the stream stops).
    public mutating func flush() -> [SpeechSegment] {
        defer {
            bufferStart += buffer.count
            buffer.removeAll(keepingCapacity: true)
            processed = 0
            soundFrames = 0
            silentRun = 0
            lastPause = nil
        }
        guard soundFrames > 0, !buffer.isEmpty else { return [] }
        return cut(at: buffer.count).map { [$0] } ?? []
    }

    /// Emits `buffer[0..<index]` and keeps the rest (re-counting its sound).
    private mutating func cut(at index: Int) -> SpeechSegment? {
        let frame = frameLength
        let pieceSound = soundFrames - countSoundFrames(from: index, to: processed)
        let piece = Array(buffer[0..<index])
        let start = Double(bufferStart) / sampleRate

        buffer.removeFirst(index)
        bufferStart += index
        processed -= index
        soundFrames = countSoundFrames(from: 0, to: processed)
        silentRun = soundFrames == 0 ? silentRun : trailingSilentFrames()
        lastPause = nil

        guard Double(pieceSound * frame) / sampleRate >= config.minSound else { return nil }
        return SpeechSegment(audio: RecordedAudio(samples: piece, sampleRate: sampleRate), start: start)
    }

    private func isLoud(at index: Int) -> Bool {
        let frame = frameLength
        var sumSquares: Float = 0
        for i in index..<(index + frame) { sumSquares += buffer[i] * buffer[i] }
        return (sumSquares / Float(frame)).squareRoot() > config.threshold
    }

    private func countSoundFrames(from: Int, to: Int) -> Int {
        let frame = frameLength
        var count = 0
        var i = from
        while i + frame <= to {
            if isLoud(at: i) { count += 1 }
            i += frame
        }
        return count
    }

    private func trailingSilentFrames() -> Int {
        let frame = frameLength
        var count = 0
        var i = processed - frame
        while i >= 0, !isLoud(at: i) {
            count += 1
            i -= frame
        }
        return count
    }
}
