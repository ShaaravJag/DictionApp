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
}
