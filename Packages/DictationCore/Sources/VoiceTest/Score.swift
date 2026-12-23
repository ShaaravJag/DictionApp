import Foundation

/// Compares what would be pasted with what was wanted.
enum Score {
    static func isRight(_ pasted: String, for sentence: Sentence) -> Bool {
        if let name = sentence.name {
            // The rest of the sentence doesn't matter, but the spelling does.
            let pattern = "(?<![\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: name))(?![\\p{L}\\p{N}])"
            return pasted.range(of: pattern, options: .regularExpression) != nil
        }
        // Whether the model adds a comma to an ordinary sentence is a matter of taste.
        // For commands and fillers, the punctuation is what's being tested.
        let exact = sentence.group == .commands || sentence.group == .fillers
        return simplified(pasted, keepingPunctuation: exact) == simplified(sentence.want, keepingPunctuation: exact)
    }

    /// "I’m late, but coming." -> "i'm late but coming". Marks inside numbers always stay ("5:30", "2.15").
    private static func simplified(_ text: String, keepingPunctuation: Bool) -> String {
        var text = text.lowercased().replacingOccurrences(of: "’", with: "'")
        if !keepingPunctuation {
            text = text.replacingOccurrences(of: "[,.!?;:]+(?=\\s|$)", with: "", options: .regularExpression)
            text = text.replacingOccurrences(of: "(?<=\\p{L})-(?=\\p{L})", with: " ", options: .regularExpression)
        }
        return text.replacingOccurrences(of: "\\.$", with: "", options: .regularExpression)
    }

    /// Every mistake, then the score for each group.
    static func report(_ results: [(sentence: Sentence, pasted: String)]) -> String {
        var mistakes = "", scores = ""
        func score(_ title: String, _ results: [(sentence: Sentence, pasted: String)]) -> String {
            let right = results.filter { isRight($0.pasted, for: $0.sentence) }.count
            return title.padding(toLength: 21, withPad: " ", startingAt: 0) + "\(right) of \(results.count)\n"
        }
        for group in Sentence.Group.allCases {
            let inGroup = results.filter { $0.sentence.group == group }
            guard !inGroup.isEmpty else { continue }
            scores += score(group.rawValue, inGroup)
            for (sentence, pasted) in inGroup where !isRight(pasted, for: sentence) {
                mistakes += """
                    said    \(oneLine(sentence.say))
                    got     \(oneLine(pasted))
                    wanted  \(oneLine(sentence.want))\n\n
                    """
            }
        }
        return mistakes + scores + score("All", results)
    }

    private static func oneLine(_ text: String) -> String { text.replacingOccurrences(of: "\n", with: "⏎") }
}
