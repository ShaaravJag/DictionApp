import AVFoundation
import DictationCore
import Foundation

/// The recordings and results on disk. They hold your voice and your names, so they stay
/// outside the project, in a folder only you can open.
struct VoiceFolder {
    struct Recording: Codable, Equatable {
        var sentence: Sentence
        var file: String
    }

    let url: URL

    static let standard = VoiceFolder(
        url: URL.applicationSupportDirectory.appending(path: "DictionApp/Voice Test", directoryHint: .isDirectory))

    private var list: URL { url.appending(path: "recordings.json") }

    /// Throws if the list is there but can't be read, rather than starting over on top of it.
    func recordings() throws -> [Recording] {
        guard FileManager.default.fileExists(atPath: list.path) else { return [] }
        return try JSONDecoder().decode([Recording].self, from: Data(contentsOf: list))
    }

    func save(_ audio: RecordedAudio, for sentence: Sentence) throws {
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // A new name every time, so results saved for an earlier take are never reused.
        let file = "\(UUID().uuidString).wav"
        try Self.write(audio, to: url.appending(path: file))
        try write(try recordings() + [Recording(sentence: sentence, file: file)], to: list)
    }

    /// Removes the latest recording, to read that sentence again.
    func removeLast() throws {
        var all = try recordings()
        guard let last = all.popLast() else { return }
        try write(all, to: list)
        try FileManager.default.removeItem(at: url.appending(path: last.file))
    }

    func audio(_ recording: Recording) throws -> RecordedAudio {
        let file = try AVAudioFile(forReading: url.appending(path: recording.file))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 48_000)
        else { throw CocoaError(.fileReadCorruptFile) }
        var samples: [Float] = []
        // One read can stop a little before the end, so keep going until there's nothing left.
        while file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let channel = buffer.floatChannelData?[0]
            else { throw CocoaError(.fileReadCorruptFile) }
            samples += UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        }
        return RecordedAudio(samples: samples, sampleRate: file.processingFormat.sampleRate)
    }

    /// Deletes the recordings and results. Anything else in the folder is left alone.
    func deleteAll() throws {
        let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        let ours = files.filter { ["wav", "json"].contains($0.pathExtension) }
        for file in ours { try FileManager.default.removeItem(at: file) }
        if ours.count == files.count { try FileManager.default.removeItem(at: url) }
    }

    func write<T: Encodable>(_ value: T, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: file, options: .atomic)
    }

    private static func write(_ audio: RecordedAudio, to url: URL) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: audio.sampleRate, channels: 1),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.samples.count)),
            let samples = buffer.floatChannelData?[0]
        else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = buffer.frameCapacity
        audio.samples.withUnsafeBufferPointer { samples.update(from: $0.baseAddress!, count: $0.count) }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    }
}
