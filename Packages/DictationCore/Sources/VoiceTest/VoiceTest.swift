import AVFoundation
import AppKit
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
        case []: try await score(.standard, model: .ultra)
        default:
            guard arguments.count == 2, arguments[0] == "--model", let model = ParakeetModel(rawValue: arguments[1])
            else {
                let models = ParakeetModel.allCases.map(\.rawValue).joined(separator: " | ")
                throw Problem("Usage: scripts/voice-test.sh [record | delete | --model <\(models)>]")
            }
            try await score(.standard, model: model)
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

    /// The same steps as a dictation into a Standard app with the default settings.
    /// Names in your contacts aren't used: only the ones in your vocabulary.
    @MainActor
    private static func score(_ folder: VoiceFolder, model: ParakeetModel) async throws {
        guard !(try folder.recordings().isEmpty) else {
            throw Problem("There's nothing to score yet. First run:  scripts/voice-test.sh record")
        }
        let vocabulary = try vocabulary()
        let results = try await results(folder, model: model, vocabulary: vocabulary)
        show(Score.report(results))
    }

    @MainActor
    static func results(
        _ folder: VoiceFolder, model: ParakeetModel, vocabulary: Vocabulary
    ) async throws -> [(sentence: Sentence, pasted: String)] {
        let words = WordLists(isSpelledRight: {
            NSSpellChecker.shared.checkSpelling(of: $0, startingAt: 0).location == NSNotFound
        })
        _ = words.dictionaryWords()
        words.setCustomNames(vocabulary.words.map(\.text))

        // Loaded only if there's a recording it hasn't heard yet.
        var loaded: ParakeetTranscriber?
        func transcriber() async throws -> ParakeetTranscriber {
            if let loaded { return loaded }
            let new = ParakeetTranscriber(model: model)
            try await new.prepare { _ in }
            await new.setCommonWordCheck { await words.isCommonWord($0) }
            await new.setVocabulary(standard: vocabulary.words, casual: [])
            loaded = new
            return new
        }
        let names = vocabulary.words.map { ([$0.text] + $0.aliases).joined(separator: " | ") }
        let heard = try await Listener(folder: folder, model: model.rawValue, names: names).heard {
            try await transcriber().transcribe($0)
        }

        let replacer = VocabularyReplacer(vocabulary.textReplacements(casual: false))
        let formatter = TextFormatter(isProperNoun: { words.isProperNoun($0) })
        return heard.map { ($0.sentence, formatter.format(replacer.apply($0.text))) }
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
