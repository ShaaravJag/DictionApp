import Foundation
import Testing

@testable import DictationCore

/// A file someone has edited by hand, with things that are easy to disturb.
private let handEdited = """
    # My words

    > a note
    ## Words

    - Shaarav | Sharav
      * Anirudh
    Tejas   |  Tehas ,Texas guy\u{20}
    Names, places and brands. Used everywhere.

    <!-- Priya
    ## Slang
    hidden -->

    ## Ideas
    not a list

    ## Slang
    fuh
    bruh
    ## Replacements
    1. gonna -> going to
    teh->the
    """

private func entries(_ markdown: String) -> [VocabularyEntry] {
    VocabularyOverview(markdown: markdown).entries
}

@Suite struct VocabularyEditTests {
    @Test(arguments: [
        (VocabularyEntry(.names, "Zoë", heard: ["Zoe", "Zoey"]), "Zoë | Zoe, Zoey"),
        (VocabularyEntry(.names, "Vihaan"), "Vihaan"),
        (VocabularyEntry(.slang, "finna", heard: ["fin a"]), "finna | fin a"),
        (VocabularyEntry(.swaps, "right now", heard: ["rn"]), "rn -> right now"),
    ])
    func addingPutsOneLineInTheRightList(entry: VocabularyEntry, line: String) throws {
        for file in [Vocabulary.template, handEdited, handEdited + "\n"] {
            let updated = try VocabularyChange.add(entry).applied(to: file)
            #expect(
                entries(updated).filter { $0.list == entry.list } == entries(file).filter { $0.list == entry.list } + [
                    entry
                ])
            #expect(entries(updated).count == entries(file).count + 1)
            // Nothing else changed: without the new line (and blank lines), it's the same file.
            let left = updated.components(separatedBy: "\n").filter { !$0.isEmpty }
            #expect(left.filter { $0 != line } == file.components(separatedBy: "\n").filter { !$0.isEmpty })
        }
    }

    @Test func addingToTheTemplateLooksTidy() throws {
        var file = try VocabularyChange.add(.init(.names, "Shaarav", heard: ["Sharav"])).applied(
            to: Vocabulary.template)
        file = try VocabularyChange.add(.init(.names, "Anirudh")).applied(to: file)
        file = try VocabularyChange.add(.init(.swaps, "the", heard: ["teh"])).applied(to: file)
        #expect(file.contains("\n\nShaarav | Sharav\nAnirudh\n\n## Slang"))
        #expect(file.hasSuffix("> e.g.  gonna -> going to\n\nteh -> the\n"))
    }

    @Test func removingTakesOutThatLineAndNothingElse() throws {
        for entry in entries(handEdited) {
            let updated = try VocabularyChange.remove(entry).applied(to: handEdited)
            let before = handEdited.components(separatedBy: "\n")
            var after = updated.components(separatedBy: "\n")
            if updated.hasSuffix("\n") { after.removeLast() }  // the last line had no line break
            #expect(before.count == after.count + 1)
            #expect(before.filter { !after.contains($0) }.count == 1)
            #expect(entries(updated) == entries(handEdited).filter { $0 != entry })
        }
    }

    @Test func changingKeepsTheListMarkAndEveryOtherLine() throws {
        let updated = try VocabularyChange.replace(
            .init(.names, "Anirudh"), with: .init(.names, "Aniruddh", heard: ["Annie rude"])
        ).applied(to: handEdited)
        #expect(updated == handEdited.replacingOccurrences(of: "  * Anirudh\n", with: "  * Aniruddh | Annie rude\n"))

        let swap = try VocabularyChange.replace(
            .init(.swaps, "going to", heard: ["gonna"]), with: .init(.swaps, "gunna", heard: ["gonna"])
        ).applied(to: handEdited)
        #expect(swap == handEdited.replacingOccurrences(of: "gonna -> going to", with: "gonna -> gunna"))
    }

    @Test func windowsLineBreaksAreKept() throws {
        let file = "## Words\r\nShaarav\r\n\r\n## Slang\r\nfuh\r\n"
        #expect(
            try VocabularyChange.add(.init(.names, "Tejas")).applied(to: file)
                == "## Words\r\nShaarav\r\nTejas\r\n\r\n## Slang\r\nfuh\r\n")
        #expect(
            try VocabularyChange.remove(.init(.names, "Shaarav")).applied(to: file)
                == "## Words\r\n\r\n## Slang\r\nfuh\r\n")
    }

    @Test func aMissingListIsCreated() throws {
        for list in VocabularyList.allCases {
            let entry = VocabularyEntry(list, "new", heard: ["old"])
            #expect(entries(try VocabularyChange.add(entry).applied(to: "")) == [entry])
            let updated = try VocabularyChange.add(entry).applied(to: "# Mine\n\n## Other\nx")
            #expect(updated.hasPrefix("# Mine\n\n## Other\nx\n\n## "))
            #expect(entries(updated) == [entry])
        }
    }

    @Test func commasSeparateSpellingsButStayInSwaps() {
        #expect(
            VocabularyEntry(.slang, " finna ", heardAs: "fin a, ,finner,")
                == .init(.slang, "finna", heard: ["fin a", "finner"]))
        #expect(VocabularyEntry(.names, "Zoë", heardAs: " ") == .init(.names, "Zoë"))
        #expect(VocabularyEntry(.swaps, "well", heardAs: "well, um") == .init(.swaps, "well", heard: ["well, um"]))
    }

    // MARK: - Words that are already there

    @Test func addingAWordAgainAddsTheNewSpellingToIt() throws {
        let once = try VocabularyChange.add(.init(.names, "shaarav", heard: ["Shah rav", "sharav"])).applied(
            to: handEdited)
        #expect(once == handEdited.replacingOccurrences(of: "- Shaarav | Sharav", with: "- Shaarav | Sharav, Shah rav"))
        #expect(try VocabularyChange.add(.init(.names, "Shaarav", heard: ["Sharav"])).applied(to: once) == once)
        #expect(try VocabularyChange.add(.init(.names, "Shaarav")).applied(to: once) == once)
    }

    @Test func addingASwapAgainChangesWhatItWrites() throws {
        let updated = try VocabularyChange.add(.init(.swaps, "gunna", heard: ["Gonna"])).applied(to: handEdited)
        #expect(updated == handEdited.replacingOccurrences(of: "1. gonna -> going to", with: "1. Gonna -> gunna"))
    }

    @Test func aCapitalLetterFixNeedsNoSpelling() throws {
        let updated = try VocabularyChange.add(.init(.names, "Vihaan", heard: ["vihaan"])).applied(to: "## Words\n")
        #expect(entries(updated) == [.init(.names, "Vihaan")])
        let swap = try VocabularyChange.add(.init(.swaps, "TV", heard: ["tv"])).applied(to: "")
        #expect(entries(swap) == [.init(.swaps, "TV", heard: ["tv"])])
    }

    @Test func aWordCannotBeRenamedToOneAlreadyThere() {
        #expect(throws: VocabularyEditError.self) {
            try VocabularyChange.replace(.init(.names, "Anirudh"), with: .init(.names, "tejas")).applied(to: handEdited)
        }
    }

    /// Only one of them could ever work.
    @Test func aSpellingBelongsToOneEntry() throws {
        let file = "## Words\nVihaan | Viven\nTejas\n## Slang\nfuh | for\n## Replacements\nrn -> right now\n"
        let taken: [VocabularyChange] = [
            .add(.init(.names, "Vivaan", heard: ["viven"])), .add(.init(.names, "Tejas", heard: ["Tehas", "Viven"])),
            .replace(.init(.names, "Tejas"), with: .init(.names, "Tejas", heard: ["Viven"])),
            .add(.init(.swaps, "4", heard: ["for"])), .add(.init(.slang, "rnn", heard: ["RN"])),
            .add(.init(.swaps, "Vivian", heard: ["Viven"])),
        ]
        for change in taken {
            #expect(throws: VocabularyEditError.self, "\(change)") { try change.applied(to: file) }
        }
        #expect {
            try taken[0].applied(to: file)
        } throws: {
            $0.localizedDescription == "“viven” already becomes “Vihaan”. Change that entry first."
        }
    }

    @Test func entriesThatAlreadyShareASpellingCanStillBeChanged() throws {
        let file = "## Words\nVihaan | Viven\nVivaan | Viven\n"
        let shared = VocabularyEntry(.names, "Vivaan", heard: ["Viven"])
        #expect(
            try VocabularyChange.replace(shared, with: .init(.names, "Vivaan", heard: ["Viven", "Vivan"])).applied(
                to: file)
                == "## Words\nVihaan | Viven\nVivaan | Viven, Vivan\n")
        #expect(
            try VocabularyChange.replace(shared, with: .init(.names, "Vivaan")).applied(to: file)
                == "## Words\nVihaan | Viven\nVivaan\n")
    }

    @Test func anEntryThatIsGoneIsNotChanged() {
        let gone = VocabularyEntry(.names, "Someone")
        #expect(throws: VocabularyEditError.self) { try VocabularyChange.remove(gone).applied(to: handEdited) }
        #expect(throws: VocabularyEditError.self) {
            try VocabularyChange.replace(gone, with: .init(.names, "Else")).applied(to: handEdited)
        }
    }

    // MARK: - Text that would break the format

    static let awkward = [
        "#1", "# x", "> x", "- x", "* x", "• x", "1. x", "a | b", "|", "x -> y", "->", "<!-- x", "<!-- x -->", "a\nb",
        "a\r\nb", "a\u{2028}b", "a\n## Slang\nb", "St. John", "a: b", "a, b", ",", "-", "", "  ", "\n", "C#", "-5",
        "24/7", "👩‍👩‍👧", "e\u{301}", "\u{301}", "--> x", String(repeating: "x", count: 41),
    ]

    @Test(arguments: awkward)
    func awkwardTextIsSavedExactlyOrRefused(text: String) {
        for file in [Vocabulary.template, handEdited, "", "<!-- never closed\n## Words\nx"] {
            let before = entries(file)
            for list in VocabularyList.allCases {
                let candidates = [
                    VocabularyEntry(list, text), .init(list, text, heard: ["zzz"]), .init(list, "zzz", heard: [text]),
                    .init(list, text, heard: [text]), .init(list, "zzz", heard: ["y", text]),
                ]
                for entry in candidates {
                    var changes = [VocabularyChange.add(entry)]
                    if let old = before.first(where: { $0.list == list }) { changes.append(.replace(old, with: entry)) }
                    for change in changes {
                        guard let updated = try? change.applied(to: file) else { continue }
                        let expected = entry.cleaned
                        #expect(entries(updated).filter { $0 == expected }.count == 1, "\(entry) in \(file)")
                        let kept = before.filter { entries(updated).contains($0) }
                        #expect(kept.count >= before.count - (changes.count == 2 ? 1 : 0))
                        #expect(entries(updated).count - before.count <= 1)
                    }
                }
            }
        }
    }

    @Test func refusalsSayWhyInPlainWords() {
        #expect(VocabularyEntry(.names, "").problem == "Type a word first.")
        #expect(VocabularyEntry(.names, "St. John").problem == "Names and slang can't contain a period, a colon or |.")
        #expect(VocabularyEntry(.slang, "#1 fan").problem?.contains("can't start with") == true)
        #expect(VocabularyEntry(.swaps, "the").problem == "Fill in both boxes.")
        #expect(VocabularyEntry(.swaps, "the", heard: ["the"]).problem == "Both boxes are the same.")
        #expect(VocabularyEntry(.swaps, "b", heard: ["a -> x"]).problem == "Neither box can contain ->")
        for fine in ["C#", "24/7", "-5", "num  ber"] {
            #expect(VocabularyEntry(.swaps, "x", heard: [fine]).problem == nil, "\(fine)")
            #expect(VocabularyEntry(.names, fine).problem == nil, "\(fine)")
        }
    }

    @Test func aCommentThatNeverClosesDoesNotSwallowNewWords() throws {
        let file = "## Words\nShaarav\n<!-- old\nTejas\n"
        let updated = try VocabularyChange.add(.init(.names, "Vihaan")).applied(to: file)
        #expect(updated == "## Words\nShaarav\nVihaan\n<!-- old\nTejas\n")
    }
}

@Suite struct VocabularyOverviewTests {
    @Test func listsWhatIsInTheFileInOrder() {
        #expect(
            entries(handEdited) == [
                .init(.names, "Shaarav", heard: ["Sharav"]), .init(.names, "Anirudh"),
                .init(.names, "Tejas", heard: ["Tehas", "Texas guy"]),
                .init(.slang, "fuh"), .init(.slang, "bruh"),
                .init(.swaps, "going to", heard: ["gonna"]), .init(.swaps, "the", heard: ["teh"]),
            ])
    }

    @Test func listsLinesThatCannotBeUsedAndWhy() {
        let file =
            "stray\n## Words\nSt. John\nShaarav\n| x\n## Replacements\ngonna = going to\n> note\n## Ideas\nlater\n"
        let unusable = VocabularyOverview(markdown: file).unusable
        #expect(unusable.map(\.number) == [1, 3, 5, 7, 10])
        #expect(unusable.map(\.text) == ["stray", "St. John", "| x", "gonna = going to", "later"])
        #expect(unusable[1].reason == "It can't contain a period or colon.")
        #expect(VocabularyOverview(markdown: Vocabulary.template).unusable.isEmpty)
    }
}

@Suite struct EverydayWordTests {
    let everyday: (String) -> Bool = { ["for", "finish", "a", "rude"].contains($0.lowercased()) }

    @Test func warnsWhenAnEverydayWordWouldAlwaysChange() async {
        #expect(
            await VocabularyEntry(.slang, "fuh", heard: ["For", "fuh huh"]).everydaySpellings(notIn: [], everyday) == [
                "For"
            ])
        #expect(
            await VocabularyEntry(.names, "Finnish", heard: ["finish"]).everydaySpellings(notIn: [], everyday) == [
                "finish"
            ])
    }

    @Test func doesNotWarnAboutPhrasesOrUnusualWords() async {
        #expect(
            await VocabularyEntry(.names, "Anirudh", heard: ["a rude", "Anirud"]).everydaySpellings(notIn: [], everyday)
                == []
        )
    }

    /// Always changing it is what a swap is for.
    @Test func doesNotWarnAboutSwaps() async {
        #expect(await VocabularyEntry(.swaps, "4", heard: ["for"]).everydaySpellings(notIn: [], everyday) == [])
    }

    @Test func doesNotWarnAgainAboutSpellingsAlreadyThere() async {
        let there = [VocabularyEntry(.slang, "fuh", heard: ["for"])]
        #expect(await VocabularyEntry(.slang, "fuhh", heard: ["For"]).everydaySpellings(notIn: there, everyday) == [])
        #expect(
            await VocabularyEntry(.names, "Ford", heard: ["for"]).everydaySpellings(notIn: there, everyday) == ["for"])
    }
}
