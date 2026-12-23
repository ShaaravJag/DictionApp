import DictationCore

/// A sentence to read aloud, and what DictionApp should paste for it in a Standard app.
struct Sentence: Codable, Equatable {
    enum Group: String, Codable, CaseIterable {
        case times = "Times"
        case numbers = "Numbers"
        case fillers = "Filler words"
        case commands = "Spoken commands"
        case everyday = "Everyday sentences"
        case names = "Names"
    }

    var group: Group
    var say: String
    var want: String
    /// The word from your vocabulary this sentence is about. Only its spelling is scored.
    var name: String?
}

extension Sentence {
    /// Everything to read: the general sentences, then one for each of your words and names.
    static func all(names: [String]) -> [Sentence] {
        general + names.prefix(mostNames).map(sentence(about:))
    }

    static let mostNames = 10

    /// The same name always gets the same sentence, so adding a name later doesn't change the others.
    static func sentence(about name: String) -> Sentence {
        let templates = [
            "I'm meeting %@ tomorrow.",
            "Can you ask %@ about it?",
            "I heard about %@ yesterday.",
            "Let me check with %@ first.",
        ]
        let number = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let text = templates[number % templates.count].replacingOccurrences(of: "%@", with: name)
        return Sentence(group: .names, say: text, want: text, name: name)
    }

    static let general: [Sentence] = [
        (Group.times, "Wake me up at five thirty.", "Wake me up at 5:30."),
        (.times, "Can we meet Tuesday at four fifteen?", "Can we meet Tuesday at 4:15?"),
        (.times, "The three thirty meeting got moved.", "The 3:30 meeting got moved."),
        (.times, "The game is from five thirty to seven.", "The game is from 5:30 to 7."),
        (.times, "I'll be there around nine forty five.", "I'll be there around 9:45."),
        (.times, "The bus leaves at ten oh five.", "The bus leaves at 10:05."),
        (.times, "Call me at six p m.", "Call me at 6pm."),

        (.numbers, "The answer is two point one five.", "The answer is 2.15."),
        (.numbers, "It costs two dollars and fifty cents.", "It costs $2.50."),
        (.numbers, "I need twenty five chairs.", "I need 25 chairs."),
        (.numbers, "About two thirds of the class came.", "About two-thirds of the class came."),
        (.numbers, "There's zero chance of that.", "There's zero chance of that."),
        (.numbers, "One in five people said yes.", "1 in 5 people said yes."),

        (.fillers, "Um, I think we should go.", "I think we should go."),
        (.fillers, "I was, uh, wondering if you're free.", "I was wondering if you're free."),
        (.fillers, "Hmm, let me think about it.", "Let me think about it."),
        (.fillers, "I went to the ER last night.", "I went to the ER last night."),

        (.commands, "Thanks for coming comma see you soon.", "Thanks for coming, see you soon."),
        (.commands, "How are you question mark", "How are you?"),
        (.commands, "That's the plan period", "That's the plan."),
        (.commands, "That was great exclamation point", "That was great!"),
        (.commands, "First point new line second point", "First point\nSecond point"),
        (.commands, "Hi everyone new paragraph thanks for coming", "Hi everyone\n\nThanks for coming"),
        (.commands, "I always use the Oxford comma.", "I always use the Oxford comma."),
        (.commands, "It was a difficult period for us.", "It was a difficult period for us."),
        (.commands, "They have a brand new line of shoes.", "They have a brand new line of shoes."),

        (.everyday, "Can you send me the notes from yesterday?", "Can you send me the notes from yesterday?"),
        (.everyday, "I'm running late but I'll be there soon.", "I'm running late but I'll be there soon."),
        (.everyday, "Let me know what you think about the plan.", "Let me know what you think about the plan."),
        (
            .everyday, "The weather is supposed to be nice this weekend.",
            "The weather is supposed to be nice this weekend."
        ),
        (
            .everyday, "I finished the homework and started on the project.",
            "I finished the homework and started on the project."
        ),
        (.everyday, "Do you want to grab dinner after practice?", "Do you want to grab dinner after practice?"),
    ].map { Sentence(group: $0.0, say: $0.1, want: $0.2) }
}
