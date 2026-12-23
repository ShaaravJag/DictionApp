import Foundation
import Testing
@testable import DictationCore

@Suite struct WordListsTests {
    /// A tiny word list, and a spell checker that knows "coding" and "john".
    func makeLists() throws -> WordLists {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("words-\(UUID()).txt")
        try "station\nJohn\nmark\nMark\n".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let spelledRight: Set = ["coding", "john", "station", "mark"]
        let lists = WordLists(files: [file.path], isSpelledRight: { spelledRight.contains($0) })
        _ = lists.dictionaryWords()
        return lists
    }

    @Test func listedAndSpelledWordsAreCommon() async throws {
        let lists = try makeLists()
        #expect(await lists.isCommonWord("Station"))
        #expect(await lists.isCommonWord("coding"))
        #expect(!(await lists.isCommonWord("Shaarav")))
        #expect(!(await lists.isCommonWord("a")))
    }

    @Test func wordsListedOnlyWithACapitalAreNames() throws {
        let lists = try makeLists()
        #expect(lists.isProperNoun("john"))
        #expect(!lists.isProperNoun("Station"))
        #expect(!lists.isProperNoun("Mark"))
        #expect(lists.isProperNoun("Priyanka"))
    }

    @Test func yourOwnNamesKeepTheirCapital() throws {
        let lists = try makeLists()
        lists.setCustomNames(["Station", "coding"])
        #expect(lists.isProperNoun("station"))
        #expect(!lists.isProperNoun("coding"))
    }
}
