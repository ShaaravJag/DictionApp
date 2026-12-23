import Foundation
import Testing

@testable import DictationCore

@Suite struct VocabularyFileTests {
    /// Runs `body` with a file in its own temporary folder, never the real vocabulary.
    func withFile(_ body: (VocabularyFile) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(VocabularyFile(url: folder.appendingPathComponent("DictionApp/Vocabulary.md")))
    }

    let fix = VocabularyChange.add(.init(.swaps, "the", heard: ["teh"]))

    @Test(arguments: [String.Encoding.utf16, .windowsCP1252])
    func aFixNeverOverwritesAFileItCannotRead(encoding: String.Encoding) throws {
        try withFile { file in
            try file.createIfNeeded()
            try "## Words\n\nZoë\n".write(to: file.url, atomically: true, encoding: encoding)
            let before = try Data(contentsOf: file.url)

            #expect(throws: (any Error).self) { try file.apply(fix) }

            let after = try Data(contentsOf: file.url)
            #expect(after == before)
        }
    }

    @Test func anUnreadableFileIsNotMistakenForAnEmptyOne() throws {
        try withFile { file in
            try file.createIfNeeded()
            try "## Words\n\nZoë\n".write(to: file.url, atomically: true, encoding: .utf16)
            #expect(throws: (any Error).self) { try file.read() }
        }
    }

    @Test func aDeletedFileReadsAsEmpty() throws {
        try withFile { file in
            let contents = try file.read()
            #expect(contents == "")
        }
    }

    @Test func aFixIsAddedAndTheRestIsKept() throws {
        try withFile { file in
            try file.createIfNeeded()
            try "## Words\n\nZoë\n".write(to: file.url, atomically: true, encoding: .utf8)
            try file.apply(fix)
            let saved = Vocabulary.parse(markdown: try file.read())
            #expect(saved.words == [Vocabulary.Term("Zoë")])
            #expect(saved.replacements == [.init(from: "teh", to: "the")])
        }
    }

    @Test func theFirstFixStartsFromTheTemplate() throws {
        try withFile { file in
            try file.apply(fix)
            let contents = try file.read()
            #expect(contents == (try fix.applied(to: Vocabulary.template)))
        }
    }

    @Test func creatingItAgainKeepsWhatIsThere() throws {
        try withFile { file in
            try file.apply(fix)
            try file.createIfNeeded()
            let contents = try file.read()
            #expect(contents == (try fix.applied(to: Vocabulary.template)))
        }
    }

    // MARK: - Undo

    @Test func undoPutsTheFileBackExactly() throws {
        try withFile { file in
            try file.createIfNeeded()
            let saved = try #require(try file.apply(fix))
            try file.undo(saved)
            let contents = try file.read()
            #expect(contents == Vocabulary.template)
        }
    }

    @Test func undoLeavesLaterEditsAlone() throws {
        try withFile { file in
            let saved = try #require(try file.apply(fix))
            let edited = try file.read() + "\nmine\n"
            try edited.write(to: file.url, atomically: true, encoding: .utf8)
            #expect(throws: VocabularyEditError.self) { try file.undo(saved) }
            let contents = try file.read()
            #expect(contents == edited)
        }
    }

    @Test func aWordAlreadyThereChangesNothing() throws {
        try withFile { file in
            try file.apply(fix)
            let again = try file.apply(fix)
            #expect(again == nil)
        }
    }
}
