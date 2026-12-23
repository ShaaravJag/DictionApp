import DictationCore
import Foundation
import Testing
@testable import VoiceTest

@Suite struct VoiceRecordingTests {
    let folder = VoiceFolder(url: FileManager.default.temporaryDirectory.appending(path: "voice-test-\(UUID())"))
    let speech = RecordedAudio(samples: (0..<48_000).map { sin(Float($0) / 20) * 0.3 }, sampleRate: 48_000)
    let sentences = ["One.", "Two.", "Three."].map { Sentence(group: .everyday, say: $0, want: $0) }

    /// Runs a session that types `keys` and records `audio` each time. Returns what it showed.
    @discardableResult
    func record(typing keys: [String], audio: [RecordedAudio]? = nil) async throws -> String {
        var keys = keys, audio = audio ?? Array(repeating: speech, count: 10), shown = ""
        try await RecordingSession(
            folder: folder, sentences: sentences, start: {}, stop: { audio.removeFirst() },
            readLine: { keys.isEmpty ? nil : keys.removeFirst() }, show: { shown += $0 }
        ).run()
        return shown
    }

    func recorded() throws -> [String] { try folder.recordings().map(\.sentence.say) }

    @Test func recordsEverySentenceInOrder() async throws {
        defer { try? folder.deleteAll() }
        let shown = try await record(typing: ["", "", "", "", "", ""])
        #expect(try recorded() == ["One.", "Two.", "Three."])
        #expect(shown.contains("All 3 sentences are recorded"))
    }

    @Test func stoppingAndCarryingOnLater() async throws {
        defer { try? folder.deleteAll() }
        try await record(typing: ["", "", "q"])
        #expect(try recorded() == ["One."])
        try await record(typing: ["", "", "", ""])
        #expect(try recorded() == ["One.", "Two.", "Three."])
    }

    @Test func redoingReplacesTheLastOne() async throws {
        defer { try? folder.deleteAll() }
        try await record(typing: ["", "", "q"])
        let first = try folder.recordings()[0].file
        try await record(typing: ["r", "", "", "q"])
        let second = try folder.recordings()[0].file
        #expect(try recorded() == ["One."])
        #expect(first != second)
        #expect(!FileManager.default.fileExists(atPath: folder.url.appending(path: first).path))
    }

    @Test func silenceAndSlipsAreNotSaved() async throws {
        defer { try? folder.deleteAll() }
        let silence = RecordedAudio(samples: Array(repeating: 0, count: 48_000), sampleRate: 48_000)
        let slip = RecordedAudio(samples: Array(repeating: 0.5, count: 4_800), sampleRate: 48_000)
        let shown = try await record(typing: ["", "", "", "", "", "", "q"], audio: [silence, slip, speech])
        #expect(try recorded() == ["One."])
        #expect(shown.contains("I couldn't hear anything."))
        #expect(shown.contains("That was too short."))
    }

    @Test func audioComesBackAsItWasRecorded() throws {
        defer { try? folder.deleteAll() }
        try folder.save(speech, for: sentences[0])
        let back = try folder.audio(try folder.recordings()[0])
        #expect(back.sampleRate == speech.sampleRate)
        #expect(back.samples == speech.samples)
    }

    @Test func onlyYouCanOpenTheFolder() throws {
        defer { try? folder.deleteAll() }
        try folder.save(speech, for: sentences[0])
        let attributes = try FileManager.default.attributesOfItem(atPath: folder.url.path)
        #expect(attributes[.posixPermissions] as? Int == 0o700)
    }

    @Test func deletingRemovesEverythingButOtherFiles() throws {
        try folder.save(speech, for: sentences[0])
        try folder.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: folder.url.path))

        try folder.save(speech, for: sentences[0])
        let note = folder.url.appending(path: "note.txt")
        try "mine".write(to: note, atomically: true, encoding: .utf8)
        try folder.deleteAll()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["note.txt"])
        try FileManager.default.removeItem(at: folder.url)
    }

    @Test func eachNameGetsASentence() {
        let all = Sentence.all(names: ["Priyanka", "Tejas"])
        #expect(all.filter { $0.group == .names }.map(\.name) == ["Priyanka", "Tejas"])
        #expect(all.filter { $0.group == .names }.allSatisfy { $0.say.contains($0.name!) })
        #expect(Set(all.map(\.say)).count == all.count)
    }
}
