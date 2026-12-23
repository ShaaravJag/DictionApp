import Foundation

/// The words of a dictation, to click the ones that came out wrong.
/// Words next to each other make a phrase: "fin" and "a" are "fin a".
public struct HeardWords: Equatable, Sendable {
    public let words: [String]
    public private(set) var picked: Range<Int>?

    /// Keeps the end of a very long dictation.
    public init(_ dictation: String) {
        // Not all punctuation: "$5", "C#" and "3:30" are written that way.
        let marks = CharacterSet(charactersIn: ".,!?;:…\"“”'‘’()[]—–-")
        words = dictation.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: marks) }
            .filter { !$0.isEmpty }
            .suffix(200)
    }

    public var phrase: String { picked.map { words[$0].joined(separator: " ") } ?? "" }

    public mutating func pickNone() { picked = nil }

    public mutating func click(_ i: Int) {
        guard let range = picked else {
            picked = i..<i + 1
            return
        }
        switch i {
        case range.lowerBound - 1: picked = i..<range.upperBound
        case range.upperBound: picked = range.lowerBound..<i + 1
        // Clicking a picked word at either end takes it out.
        case range.lowerBound: picked = range.count == 1 ? nil : i + 1..<range.upperBound
        case range.upperBound - 1: picked = range.lowerBound..<i
        default: picked = i..<i + 1
        }
    }
}
