import DictationCore
import Foundation
import Testing
@testable import VoiceTest

/// The whole voice test with one of the Mac's voices and the real speech model.
/// Like the other model tests, it only runs when DICTATION_E2E=1 is set.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["DICTATION_E2E"] == "1"))
struct VoiceTestIntegrationTests {
    @Test func scoresEverySentence() async throws {
        let folder = VoiceFolder(url: FileManager.default.temporaryDirectory.appending(path: "voice-test-\(UUID())"))
        defer { try? folder.deleteAll() }
        let names = ["Priyanka", "Tejas", "Vihaan"]
        let sentences = Sentence.all(names: names)
        let audio = try await synthesizeAll(sentences.map(\.say))
        for (sentence, audio) in zip(sentences, audio) { try folder.save(audio, for: sentence) }

        let vocabulary = Vocabulary(words: names.map { Vocabulary.Term($0) })
        let results = try await VoiceTest.results(folder, model: .ultra, vocabulary: vocabulary)
        print(Score.report(results))

        #expect(results.count == Sentence.general.count + names.count)
        let everyday = results.filter { $0.sentence.group == .everyday }
        #expect(everyday.allSatisfy { Score.isRight($0.pasted, for: $0.sentence) })
    }
}
