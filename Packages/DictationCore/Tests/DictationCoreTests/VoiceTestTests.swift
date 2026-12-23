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

@Suite struct VoiceScoringTests {
    func isRight(_ group: Sentence.Group, want: String, got: String, name: String? = nil) -> Bool {
        Score.isRight(got, for: Sentence(group: group, say: "", want: want, name: name))
    }

    @Test func ignoresPunctuationTheModelChose() {
        #expect(isRight(.everyday, want: "I'm late but I'll be there.", got: "I’m late, but I'll be there"))
        #expect(isRight(.numbers, want: "About two-thirds came.", got: "About two thirds came."))
        #expect(!isRight(.everyday, want: "I'll be there.", got: "I'll be here."))
    }

    @Test func numbersAndTimesMustBeExact() {
        #expect(!isRight(.times, want: "Wake me up at 5:30.", got: "Wake me up at 5.30."))
        #expect(!isRight(.numbers, want: "The answer is 2.15.", got: "The answer is 2:15."))
        #expect(!isRight(.numbers, want: "It costs $2.50.", got: "It costs 2.50."))
    }

    @Test func commandsAndFillersCountPunctuation() {
        #expect(isRight(.commands, want: "How are you?", got: "How are you?"))
        #expect(!isRight(.commands, want: "How are you?", got: "How are you question mark"))
        #expect(!isRight(.commands, want: "First point\nSecond point", got: "First point second point"))
        #expect(!isRight(.fillers, want: "I was wondering.", got: "I was, wondering."))
        #expect(isRight(.commands, want: "First point\nSecond point", got: "First point\nSecond point."))
    }

    @Test func namesOnlyNeedYourSpelling() {
        #expect(isRight(.names, want: "Ask Tejas about it.", got: "asked Tejas about that", name: "Tejas"))
        #expect(!isRight(.names, want: "Ask Tejas about it.", got: "Ask tejas about it.", name: "Tejas"))
        #expect(!isRight(.names, want: "Ask Sam about it.", got: "Ask Samir about it.", name: "Sam"))
    }

    @Test func reportListsMistakesAndCounts() {
        let sentences = Sentence.general.filter { $0.group == .times }.prefix(2)
        let report = Score.report(sentences.map { ($0, $0.say == sentences.first?.say ? $0.want : "Something else") })
        #expect(report.contains("got     Something else"))
        #expect(report.contains("Times                1 of 2"))
        #expect(report.contains("All                  1 of 2"))
        #expect(!report.contains("Numbers"))
    }

    @Test func heardTextIsReusedUntilSomethingChanges() async throws {
        let folder = VoiceFolder(url: FileManager.default.temporaryDirectory.appending(path: "voice-test-\(UUID())"))
        defer { try? folder.deleteAll() }
        let sentence = Sentence(group: .everyday, say: "One.", want: "One.")
        let beep = RecordedAudio(samples: Array(repeating: 0.3, count: 48_000), sampleRate: 48_000)
        try folder.save(beep, for: sentence)

        var listened = 0
        func hear(_ names: [String]) async throws -> [String] {
            try await Listener(folder: folder, model: "ultra", names: names).heard { _ in
                listened += 1
                return "one"
            }.map(\.text)
        }
        #expect(try await hear(["Tejas"]) == ["one"])
        #expect(try await hear(["Tejas"]) == ["one"])
        #expect(listened == 1)
        _ = try await hear(["Tejas", "Priyanka"])  // the names it listens for changed
        #expect(listened == 2)
        try folder.removeLast()
        try folder.save(beep, for: sentence)  // read again
        _ = try await hear(["Tejas", "Priyanka"])
        #expect(listened == 3)
    }
}
