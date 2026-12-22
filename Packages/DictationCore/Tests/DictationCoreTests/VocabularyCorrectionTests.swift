import Testing
@testable import DictationCore

@Suite struct VocabularyCorrectionTests {
    @Test func addsNewNameToTemplateWordsSection() {
        let updated = Vocabulary.addingCorrection(heard: "Sharav", meant: "Shaarav", to: Vocabulary.template)
        let v = Vocabulary.parse(markdown: updated)
        #expect(v.words == [Vocabulary.Term("Shaarav", aliases: ["Sharav"])])
        #expect(v.slang == [Vocabulary.Term("fuh")])
        #expect(updated.contains("\n\nShaarav | Sharav\n\n## Slang"))
        // Everything else is untouched.
        #expect(updated.replacingOccurrences(of: "\nShaarav | Sharav\n", with: "") == Vocabulary.template)
    }

    @Test func secondNameGoesRightAfterTheFirst() {
        var file = Vocabulary.addingCorrection(heard: "Sharav", meant: "Shaarav", to: Vocabulary.template)
        file = Vocabulary.addingCorrection(heard: "Annie rude", meant: "Anirudh", to: file)
        #expect(file.contains("Shaarav | Sharav\nAnirudh | Annie rude\n\n## Slang"))
    }

    @Test func mergesAliasIntoExistingLineWithoutDuplicates() {
        let file = "## Words\n- Anirudh | Anirud\n\n## Slang\nfuh\n"
        let once = Vocabulary.addingCorrection(heard: "annie rude", meant: "anirudh", to: file)
        #expect(once == "## Words\n- Anirudh | Anirud, annie rude\n\n## Slang\nfuh\n")
        #expect(Vocabulary.addingCorrection(heard: "Anirud", meant: "Anirudh", to: once) == once)
    }

    @Test func caseOnlyFixAddsTheNameWithoutAlias() {
        let file = Vocabulary.addingCorrection(heard: "shaarav", meant: "Shaarav", to: "## Words\n")
        #expect(Vocabulary.parse(markdown: file).words == [Vocabulary.Term("Shaarav")])
    }

    @Test func createsWordsSectionWhenMissing() {
        let file = "# My Vocabulary\n\n## Slang\nfuh\n"
        let updated = Vocabulary.addingCorrection(heard: "Tehas", meant: "Tejas", to: file)
        let v = Vocabulary.parse(markdown: updated)
        #expect(v.words == [Vocabulary.Term("Tejas", aliases: ["Tehas"])])
        #expect(v.slang == [Vocabulary.Term("fuh")])
    }

    @Test func rejectsBadInput() {
        #expect(Vocabulary.correctionProblem(heard: "", meant: "Tejas") != nil)
        #expect(Vocabulary.correctionProblem(heard: "Tehas", meant: "Tejas.") != nil)
        #expect(Vocabulary.correctionProblem(heard: "a, b", meant: "Tejas") != nil)
        #expect(Vocabulary.correctionProblem(heard: "Tehas", meant: "Tejas | x") != nil)
        #expect(Vocabulary.correctionProblem(heard: "Annie rude", meant: "Anirudh") == nil)
    }
}

@Suite struct VocabularyReplacementTests {
    @Test func addsToTemplateReplacements() {
        let updated = Vocabulary.addingReplacement(heard: "gonna", written: "going to", to: Vocabulary.template)
        let parsed = Vocabulary.parse(markdown: updated)
        #expect(parsed.replacements == [Vocabulary.Replacement(from: "gonna", to: "going to")])
        #expect(parsed.slang == Vocabulary.parse(markdown: Vocabulary.template).slang)
        #expect(updated.contains("> e.g.  gonna -> going to\n\ngonna -> going to"))
    }

    @Test func updatesExistingLineAndAppendsNew() {
        var file = Vocabulary.addingReplacement(heard: "kool", written: "cool", to: Vocabulary.template)
        file = Vocabulary.addingReplacement(heard: "Kool", written: "kewl", to: file)
        file = Vocabulary.addingReplacement(heard: "rn", written: "right now", to: file)
        #expect(
            Vocabulary.parse(markdown: file).replacements == [
                .init(from: "Kool", to: "kewl"), .init(from: "rn", to: "right now"),
            ])
        #expect(Vocabulary.addingReplacement(heard: "rn", written: "right now", to: file) == file)
    }

    @Test func updatesSwapsWrittenAsListItems() {
        let file = "## Replacements\n\n- gonna -> going to\n2. teh -> the\n"
        #expect(
            Vocabulary.addingReplacement(heard: "gonna", written: "gunna", to: file)
                == "## Replacements\n\n- gonna -> gunna\n2. teh -> the\n")
        #expect(Vocabulary.addingReplacement(heard: "teh", written: "the", to: file) == file)
    }

    @Test func rejectsSwapsTheFileWouldReadAsSomethingElse() {
        for heard in ["#1", "> quote", "<!-- hi", "- item", "2. two"] {
            #expect(Vocabulary.replacementProblem(heard: heard, written: "x") != nil, "\(heard)")
        }
        for heard in ["C#", "24/7", "-5", "num  ber"] {
            #expect(Vocabulary.replacementProblem(heard: heard, written: "x") == nil, "\(heard)")
        }
    }

    @Test func createsSectionWhenMissing() {
        let updated = Vocabulary.addingReplacement(heard: "teh", written: "the", to: "# Vocab\n\n## Words\n\nShaarav\n")
        let parsed = Vocabulary.parse(markdown: updated)
        #expect(parsed.replacements == [.init(from: "teh", to: "the")])
        #expect(parsed.words == [Vocabulary.Term("Shaarav")])
    }

    @Test func validation() {
        #expect(Vocabulary.replacementProblem(heard: "", written: "x") != nil)
        #expect(Vocabulary.replacementProblem(heard: "a -> b", written: "x") != nil)
        #expect(Vocabulary.replacementProblem(heard: "teh", written: "the") == nil)
    }
}
