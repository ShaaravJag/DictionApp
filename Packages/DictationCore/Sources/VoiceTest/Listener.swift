import DictationCore
import Foundation

/// What a speech model wrote for each recording. It's saved, so a changed text rule can be
/// scored in a second, on exactly the same words.
struct Listener {
    let folder: VoiceFolder
    let model: String
    /// The names it listens for. If they change, so can what it hears.
    let names: [String]

    private struct Saved: Codable {
        var names: [String]
        var text: [String: String]  // by recording file
    }

    func heard(
        transcribe: (RecordedAudio) async throws -> String
    ) async throws -> [(sentence: Sentence, text: String)] {
        let file = folder.url.appending(path: "heard-\(model).json")
        var saved = Saved(names: names, text: [:])
        if let data = try? Data(contentsOf: file), let earlier = try? JSONDecoder().decode(Saved.self, from: data),
            earlier.names == names
        {
            saved = earlier
        }

        var result: [(sentence: Sentence, text: String)] = []
        for recording in try folder.recordings() {
            if saved.text[recording.file] == nil {
                saved.text[recording.file] = try await transcribe(try folder.audio(recording))
            }
            result.append((recording.sentence, saved.text[recording.file] ?? ""))
        }
        try folder.write(saved, to: file)
        return result
    }
}
