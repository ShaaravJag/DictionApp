import Testing
@testable import DictationCore

@Suite struct TextFormatterTests {
    let formatter = TextFormatter()

    @Test func trimsAndCapitalizes() {
        #expect(formatter.format("  hello there.  ") == "Hello there.")
    }

    @Test func emptyStaysEmpty() {
        #expect(formatter.format("   ") == "")
    }

    @Test func removesLeadingFiller() {
        #expect(formatter.format("Um, so I was thinking.") == "So I was thinking.")
    }

    @Test func removesMidSentenceFillers() {
        #expect(formatter.format("I think, uh, we should go.") == "I think, we should go.")
    }

    @Test func recapitalizesAfterFillerAtSentenceStart() {
        #expect(formatter.format("That's fine. Uh, let's meet at five.") == "That's fine. Let's meet at 5.")
    }

    @Test func keepsWordsThatContainFillers() {
        // "um" inside "umbrella" and "er" inside "never" must survive.
        #expect(formatter.format("Bring an umbrella, never forget.") == "Bring an umbrella, never forget.")
    }

    @Test func fillerRemovalCanBeDisabled() {
        let keep = TextFormatter(removeFillers: false)
        #expect(keep.format("um, okay") == "Um, okay")
    }
}

/// Words that look like fillers but aren't, and what's left behind when a filler goes.
@Suite struct FillerWordTests {
    @Test(arguments: [
        ("I went to the ER last night.", "I went to the ER last night."),
        ("Er, I think so.", "I think so."),
        ("The screw is 10 mm wide.", "The screw is 10 mm wide."),
        ("The screw is ten mm wide.", "The screw is 10 mm wide."),
        ("MM, that works.", "That works."),
        ("The dentist told me to say ah.", "The dentist told me to say ah."),
        ("He said ah and left.", "He said ah and left."),
        ("He said, ah, maybe later.", "He said, maybe later."),
        ("Ah, I see.", "I see."),
        ("Hm, let me think.", "Let me think."),
        ("Mm-hmm, that works.", "Mm-hmm, that works."),
        ("Uh-huh, I know.", "Uh-huh, I know."),
        ("Uh-oh.", "Uh-oh."),
    ])
    func fillersAndRealWords(model: String, expected: String) {
        #expect(TextFormatter().format(model) == expected)
    }

    @Test(arguments: [
        ("I was, uh, wondering if you're free.", "I was wondering if you're free."),
        ("I'm, um, not sure.", "I'm not sure."),
        ("It’s, uh, on the table.", "It’s on the table."),
        ("I went to the, uh, um, store.", "I went to the store."),
        ("But, um, I can't.", "But I can't."),
        ("I need eggs, uh, milk and bread.", "I need eggs, milk and bread."),
        ("I think, uh, we should go.", "I think, we should go."),
        ("After that, um, we left.", "After that, we left."),
        ("Come on, uh, let's go.", "Come on, let's go."),
        ("She was, um. I don't know.", "She was, I don't know."),
        ("I was, um... thinking.", "I was thinking."),
        ("The thing is, um, we can't.", "The thing is, we can't."),
    ])
    func commasAroundFillers(model: String, expected: String) {
        #expect(TextFormatter().format(model) == expected)
    }
}
