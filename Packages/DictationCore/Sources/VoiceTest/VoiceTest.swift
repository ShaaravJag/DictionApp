import AVFoundation
import DictationCore
import Foundation

/// Scores dictation with your own voice. Run it with scripts/voice-test.sh.
@main
struct VoiceTest {
    static func main() async {
        do {
            try await run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            show("\(error.localizedDescription)\n")
            exit(1)
        }
    }

    @MainActor
    static func run(_ arguments: [String]) async throws {
        switch arguments {
        case ["record"]: try await record(in: .standard)
        case ["delete"]: try await delete(.standard)
        default: throw Problem("Usage: scripts/voice-test.sh [record | delete]")
        }
    }

    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// The app's own file. This tool only ever reads it.
    static func vocabulary() throws -> Vocabulary {
        let url = URL.applicationSupportDirectory.appending(path: "DictionApp/Vocabulary.md")
        return Vocabulary.parse(markdown: try VocabularyFile(url: url).read())
    }

    @MainActor
    private static func record(in folder: VoiceFolder) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw Problem(
                "macOS isn't letting this window use the microphone. Allow it in System Settings > "
                    + "Privacy & Security > Microphone, or run this in the Terminal app.")
        }
        let recorder = AudioRecorder()
        try await RecordingSession(
            folder: folder,
            sentences: Sentence.all(names: try vocabulary().words.map(\.text)),
            start: { try recorder.start() },
            stop: { recorder.stop() },
            readLine: typedLine,
            show: show
        ).run()
    }

    private static func delete(_ folder: VoiceFolder) async throws {
        guard FileManager.default.fileExists(atPath: folder.url.path) else {
            show("There are no recordings to delete.\n")
            return
        }
        show("Delete all \(try folder.recordings().count) recordings and their results? This can't be undone. (y/n) ")
        guard await typedLine()?.lowercased() == "y" else {
            show("Nothing was deleted.\n")
            return
        }
        try folder.deleteAll()
        show("Deleted.\n")
    }

    /// Waits off the main thread, which the recorder needs if you switch microphones.
    private static func typedLine() async -> String? {
        await Task.detached { Swift.readLine()?.trimmingCharacters(in: .whitespaces) }.value
    }

    private static func show(_ text: String) {
        FileHandle.standardOutput.write(Data(text.utf8))
    }
}
