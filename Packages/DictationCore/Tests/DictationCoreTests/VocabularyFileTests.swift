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

    func addWord(_ contents: String) -> String {
        Vocabulary.addingReplacement(heard: "teh", written: "the", to: contents)
    }

    @Test(arguments: [String.Encoding.utf16, .windowsCP1252])
    func aFixNeverOverwritesAFileItCannotRead(encoding: String.Encoding) throws {
        try withFile { file in
            try file.createIfNeeded()
            try "## Words\n\nZoë\n".write(to: file.url, atomically: true, encoding: encoding)
            let before = try Data(contentsOf: file.url)

            #expect(throws: (any Error).self) { try file.edit(addWord) }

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
            try file.edit(addWord)
            let saved = Vocabulary.parse(markdown: try file.read())
            #expect(saved.words == [Vocabulary.Term("Zoë")])
            #expect(saved.replacements == [.init(from: "teh", to: "the")])
        }
    }

    @Test func theFirstFixStartsFromTheTemplate() throws {
        try withFile { file in
            try file.edit(addWord)
            let contents = try file.read()
            #expect(contents == addWord(Vocabulary.template))
        }
    }

    @Test func creatingItAgainKeepsWhatIsThere() throws {
        try withFile { file in
            try file.edit(addWord)
            try file.createIfNeeded()
            let contents = try file.read()
            #expect(contents == addWord(Vocabulary.template))
        }
    }
}
