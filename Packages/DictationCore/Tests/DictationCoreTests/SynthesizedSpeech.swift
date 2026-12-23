import AVFoundation
import DictationCore
import Foundation
import Testing

/// A sentence read aloud by one of the Mac's voices, for tests with the real speech model.
func synthesize(_ sentence: String, voice: String? = nil, rate: Int? = nil) throws -> RecordedAudio {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
        "dictation-e2e-\(UUID().uuidString).aiff")
    defer { try? FileManager.default.removeItem(at: url) }
    let say = Process()
    say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    say.arguments =
        ["-o", url.path] + (voice.map { ["-v", $0] } ?? []) + (rate.map { ["-r", "\($0)"] } ?? []) + [sentence]
    try say.run()
    say.waitUntilExit()

    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    return RecordedAudio(samples: samples, sampleRate: format.sampleRate)
}

/// The same for many sentences, four at a time.
func synthesizeAll(_ sentences: [String]) async throws -> [RecordedAudio] {
    try await withThrowingTaskGroup(of: [(Int, RecordedAudio)].self) { group in
        for first in 0..<4 {
            group.addTask {
                try stride(from: first, to: sentences.count, by: 4).map { ($0, try synthesize(sentences[$0])) }
            }
        }
        var all: [(Int, RecordedAudio)] = []
        for try await some in group { all += some }
        return all.sorted { $0.0 < $1.0 }.map(\.1)
    }
}
