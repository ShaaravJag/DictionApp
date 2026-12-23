import Testing

@testable import DictationCore

@Suite struct HeardWordsTests {
    @Test func splitsADictationIntoWordsWithoutPunctuation() {
        #expect(HeardWords("I'm fin a head out, okay?").words == ["I'm", "fin", "a", "head", "out", "okay"])
        #expect(
            HeardWords("“Ask Sharav,” (he said)… at 3:30 — $5").words == [
                "Ask", "Sharav", "he", "said", "at", "3:30", "$5",
            ])
        #expect(HeardWords("  \n ").words == [])
    }

    @Test func clickingWordsNextToEachOtherMakesAPhrase() {
        var heard = HeardWords("I'm fin a head out")
        heard.click(1)
        #expect(heard.phrase == "fin")
        heard.click(2)
        #expect(heard.phrase == "fin a")
        heard.click(0)
        #expect(heard.phrase == "I'm fin a")
    }

    @Test func clickingAWordFurtherAwayStartsAgain() {
        var heard = HeardWords("I'm fin a head out")
        heard.click(1)
        heard.click(4)
        #expect(heard.phrase == "out")
    }

    @Test func clickingAPickedWordTakesItOut() {
        var heard = HeardWords("I'm fin a head out")
        for i in 1...3 { heard.click(i) }
        heard.click(3)
        #expect(heard.phrase == "fin a")
        heard.click(1)
        #expect(heard.phrase == "a")
        heard.click(2)
        #expect(heard.phrase == "")
        for i in 1...3 { heard.click(i) }
        heard.click(2)  // in the middle: just that one
        #expect(heard.phrase == "a")
    }

    @Test func aLongDictationShowsItsEnd() {
        let heard = HeardWords((1...500).map(String.init).joined(separator: " "))
        #expect(heard.words.count == 200)
        #expect(heard.words.last == "500")
    }

    /// The point of clicking: a swap for what was picked must change that dictation next time.
    @Test(arguments: [
        "We're goin' home, 'cause it's late.", "I want four you.", "Meet at three thirty p m.",
        "“Ask Sharav,” (he said)…",
        "Well, um, fin, a head — out!", "rock-n-roll at 3.30: $5 'hello there'",
    ])
    func whateverYouPickIsFoundNextTime(raw: String) {
        let count = HeardWords(raw).words.count
        for first in 0..<count {
            var heard = HeardWords(raw)
            for i in first..<count {
                heard.click(i)
                let fixed = VocabularyReplacer([.init(from: heard.phrase, to: "ZZZ")]).apply(raw)
                #expect(fixed.contains("ZZZ"), "\(heard.phrase)")
            }
        }
    }

    @Test func aPhraseDoesNotCrossPunctuation() {
        var heard = HeardWords("fin, a head")
        heard.click(0)
        heard.click(1)
        #expect(heard.phrase == "a")
        heard.click(2)
        #expect(heard.phrase == "a head")
    }

    @Test func clickingKeepsWhatYouTyped() {
        var heard = HeardWords("I'm fin a head out")
        var box = heard.click(1, in: "typed, by hand", of: .slang)
        #expect(box == "typed, by hand, fin")
        box = heard.click(2, in: box, of: .slang)
        #expect(box == "typed, by hand, fin a")
        box = heard.click(4, in: box, of: .slang)
        #expect(box == "typed, by hand, out")
        box = heard.click(4, in: box, of: .slang)
        #expect(box == "typed, by hand")
        #expect(heard.click(0, in: "", of: .names) == "I'm")
    }

    /// A swap is for one thing, so the picked words are the whole box.
    @Test func clickingFillsTheBoxOfASwap() {
        var heard = HeardWords("I'm fin a head out")
        #expect(heard.click(1, in: "typed", of: .swaps) == "fin")
        #expect(heard.click(2, in: "fin", of: .swaps) == "fin a")
    }
}
