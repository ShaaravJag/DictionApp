import DictationCore
import Foundation

/// Reads the sentences aloud with you, one at a time. Everything is saved as you go,
/// so you can stop and carry on later.
struct RecordingSession {
    let folder: VoiceFolder
    let sentences: [Sentence]
    let start: () throws -> Void
    let stop: () -> RecordedAudio
    /// The next line typed, or nil when there's no more input.
    let readLine: () async -> String?
    let show: (String) -> Void

    func run() async throws {
        show("Read each sentence the way you normally talk. Say words like \"comma\" out loud.\n")
        while let (number, sentence) = try next() {
            show("\n\(number) of \(sentences.count)   \(sentence.say)\n")
            show("Return = start    r = redo the last one    q = stop for now\n")
            guard let choice = await readLine()?.lowercased(), choice != "q" else {
                show("Stopped. Run the same command to carry on.\n")
                return
            }
            if choice == "r" {
                try folder.removeLast()
                continue
            }

            try start()
            show("● Recording. Read it, then press Return.\n")
            let finished = await readLine() != nil
            let audio = stop()
            if let problem = Self.problem(with: audio) {
                show("\(problem) Let's try that one again.\n")
            } else {
                try folder.save(audio, for: sentence)
            }
            guard finished else { return }
        }
        show("\nAll \(sentences.count) sentences are recorded. Now run:  scripts/voice-test.sh\n")
    }

    /// The first sentence without a recording.
    private func next() throws -> (number: Int, sentence: Sentence)? {
        let done = Set(try folder.recordings().map(\.sentence.say))
        return sentences.enumerated().first { !done.contains($0.element.say) }.map { ($0.offset + 1, $0.element) }
    }

    static func problem(with audio: RecordedAudio) -> String? {
        if audio.duration < 0.5 { return "That was too short." }
        // Speech peaks well above this. A microphone macOS has blocked gives pure silence.
        if (audio.samples.map(abs).max() ?? 0) < 0.01 { return "I couldn't hear anything." }
        return nil
    }
}
