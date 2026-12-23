import Foundation

/// The words of a dictation, to click the ones that came out wrong.
///
/// Make it from what the speech model wrote, before swaps and formatting: a swap for the picked words
/// has to find them there. On screen "four" may already have become "4".
public struct HeardWords: Equatable, Sendable {
    public let words: [String]
    public private(set) var picked: Range<Int>?
    /// Words with punctuation before them. A phrase can't cross it, or a swap wouldn't find the phrase.
    private let afterPunctuation: Set<Int>

    /// Keeps the end of a very long dictation.
    public init(_ dictation: String) {
        // Not all punctuation: "$5", "C#", "3:30" and "goin'" are written that way.
        let marks = CharacterSet(charactersIn: ".,!?;:…\"“”‘’()[]—–-")
        var words: [String] = []
        var afterPunctuation: Set<Int> = []
        var sawPunctuation = false
        for written in dictation.split(whereSeparator: \.isWhitespace) {
            let word = written.trimmingCharacters(in: marks)
            if word.isEmpty {
                sawPunctuation = true
                continue
            }
            if sawPunctuation || !written.hasPrefix(word) { afterPunctuation.insert(words.count) }
            sawPunctuation = !written.hasSuffix(word)
            words.append(word)
        }
        let dropped = max(0, words.count - 200)
        self.words = Array(words.dropFirst(dropped))
        self.afterPunctuation = Set(afterPunctuation.map { $0 - dropped })
    }

    /// The picked words. Words next to each other make a phrase: "fin" and "a" are "fin a".
    public var phrase: String { picked.map { words[$0].joined(separator: " ") } ?? "" }

    public mutating func pickNone() { picked = nil }

    public mutating func click(_ i: Int) {
        guard let range = picked else {
            picked = i..<i + 1
            return
        }
        switch i {
        case range.lowerBound - 1 where !afterPunctuation.contains(range.lowerBound): picked = i..<range.upperBound
        case range.upperBound where !afterPunctuation.contains(i): picked = range.lowerBound..<i + 1
        // Clicking a picked word at either end takes it out.
        case range.lowerBound: picked = range.count == 1 ? nil : i + 1..<range.upperBound
        case range.upperBound - 1: picked = range.lowerBound..<i
        default: picked = i..<i + 1
        }
    }

    /// Clicks a word and returns what the "heard" box should say: the phrase takes the place of
    /// the one picked before, and spellings you typed stay. A swap has room for only one thing.
    public mutating func click(_ i: Int, in box: String, of list: VocabularyList) -> String {
        let before = phrase
        click(i)
        if list == .swaps { return phrase }
        var spellings = box.components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if spellings.last == before { spellings.removeLast() }
        if !phrase.isEmpty, !spellings.contains(phrase) { spellings.append(phrase) }
        return spellings.joined(separator: ", ")
    }
}
