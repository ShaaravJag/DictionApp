import Testing
@testable import DictationCore

@Suite struct SpokenPunctuationTests {
    let names: Set<String> = ["sam", "sarah"]
    var formatter: TextFormatter {
        let names = self.names
        return TextFormatter(isProperNoun: { names.contains($0.lowercased()) })
    }

    @Test func commaAndQuestionMarkReplaceModelPunctuation() {
        #expect(formatter.format("Hello, comma, how are you question mark.") == "Hello, how are you?")
    }

    @Test func exclamationPoint() {
        #expect(formatter.format("Wait exclamation point") == "Wait!")
        #expect(formatter.format("Wait exclamation mark.") == "Wait!")
    }

    @Test func colonAndNewParagraph() {
        #expect(formatter.format("Dear Sam colon new paragraph thanks") == "Dear Sam:\n\nThanks")
        #expect(formatter.format("Dear Sam, colon. New paragraph. Thanks.") == "Dear Sam:\n\nThanks.")
    }

    @Test func newLineKeepsSentenceEndingPunctuation() {
        #expect(formatter.format("First item. New line. Second item.") == "First item.\nSecond item.")
    }

    @Test func periodUsedAsAWordStaysAWord() {
        #expect(formatter.format("for a period of time") == "For a period of time")
        #expect(formatter.format("The trial period ends Friday.") == "The trial period ends Friday.")
    }

    @Test func spokenPeriodStartsNewSentence() {
        #expect(formatter.format("I'm done period see you later") == "I'm done. See you later")
    }

    @Test func quotes() {
        #expect(formatter.format("she said open quote hi close quote") == "She said \"hi\"")
    }

    @Test func parentheses() {
        #expect(
            formatter.format("Bring snacks open paren chips or fruit close paren please.")
                == "Bring snacks (chips or fruit) please.")
    }

    @Test func commaLowercasesWrongCapitalButKeepsNames() {
        #expect(formatter.format("Thanks. Comma. Sarah will call.") == "Thanks, Sarah will call.")
        #expect(formatter.format("Okay. Comma. The plan works.") == "Okay, the plan works.")
    }

    @Test func emDashAndEllipsis() {
        #expect(formatter.format("It was great em dash really great") == "It was great—really great")
        #expect(formatter.format("Well dot dot dot maybe") == "Well… maybe")
    }

    @Test func literalUseAfterArticle() {
        #expect(formatter.format("Add a comma here.") == "Add a comma here.")
    }

    @Test func automaticPunctuationPassesThroughUnchanged() {
        #expect(formatter.format("Sounds good. See you at 5.") == "Sounds good. See you at 5.")
        #expect(formatter.format("Can you send it today? Thanks!") == "Can you send it today? Thanks!")
    }

    @Test func canBeTurnedOff() {
        let off = TextFormatter(spokenPunctuation: false)
        #expect(off.format("Hello comma there") == "Hello comma there")
    }
}

@Suite struct SpokenPunctuationFixesTests {
    let formatter = TextFormatter()

    @Test func pluralParentheses() {
        #expect(formatter.format("Bring snacks. Open parentheses. Chips. Close parentheses.") == "Bring snacks (chips)")
    }

    @Test func colinHeardForColonBeforeLineBreak() {
        #expect(
            formatter.format("Dear Sam, Colin. New paragraph. Thanks for the update!")
                == "Dear Sam:\n\nThanks for the update!")
        #expect(formatter.format("Here's the list, Colin.") == "Here's the list:")
    }

    @Test func colinAsANameStaysAName() {
        #expect(formatter.format("Colin is coming over later.") == "Colin is coming over later.")
        #expect(formatter.format("Tell Colin I said hi.") == "Tell Colin I said hi.")
    }

    @Test func bareQuoteWithEndQuote() {
        #expect(formatter.format("He said quote I'm tired end quote and left.") == "He said \"I'm tired\" and left.")
    }

    @Test func quoteUnquoteIdiomStaysWords() {
        #expect(formatter.format("The so-called quote unquote experts.") == "The so-called quote unquote experts.")
    }

    @Test func noPeriodAfterSpokenExclamation() {
        #expect(formatter.format("I love music exclamation point exclamation point.") == "I love music!!")
    }
}

/// "comma", "period" and "new line" are also ordinary words.
@Suite struct CommandWordsInSentencesTests {
    @Test(arguments: [
        "I always use the Oxford comma.",
        "There's a missing comma here.",
        "Remove that extra comma.",
        "You forgot the second comma.",
        "It's the second comma that matters.",
        "I use the Oxford comma and you don't.",
        "It was a difficult period for us.",
        "It's been a rough period.",
        "We had a really difficult period.",
        "I have a quiz in third period.",
        "My second period teacher is nice.",
        "Dinosaurs lived in the Jurassic period.",
        "The rebate period ended.",
        "The return period starts Monday.",
        "They have a brand new line of shoes.",
        "Our exciting new line of shoes.",
    ])
    func staysAWord(model: String) {
        #expect(TextFormatter().format(model) == model)
    }

    @Test(arguments: [
        ("I'm done period", "I'm done."),
        ("Hi John comma", "Hi John,"),
        ("That's the plan period", "That's the plan."),
        ("The test was difficult period", "The test was difficult."),
        ("She's the best period", "She's the best."),
        ("He finished third period", "He finished third."),
        ("I studied at Oxford comma then moved", "I studied at Oxford, then moved"),
        ("Something is missing comma I think", "Something is missing, I think"),
        ("First comma we should eat", "First, we should eat"),
        ("He came in second comma I came in third", "He came in second, I came in third"),
        ("I'm the first comma she's the second", "I'm the first, she's the second"),
        ("For the first comma I chose blue", "For the first, I chose blue"),
        ("She's the last comma I think", "She's the last, I think"),
        ("I came in second period", "I came in second."),
        ("It was rough period. We got through it.", "It was rough. We got through it."),
        ("First point new line second point", "First point\nSecond point"),
        ("I'll be there new line of course", "I'll be there\nOf course"),
        ("I'm done period of course", "I'm done. Of course"),
        ("Buy eggs comma milk comma and bread", "Buy eggs, milk, and bread"),
    ])
    func stillACommand(said: String, expected: String) {
        #expect(TextFormatter().format(said) == expected)
    }
}
