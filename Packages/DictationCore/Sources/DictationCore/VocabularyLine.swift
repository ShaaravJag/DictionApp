import Foundation

/// The three lists in the vocabulary file.
public enum VocabularyList: CaseIterable, Sendable {
    /// `## Words`: names and terms, used in every app.
    case names
    /// `## Slang`: used only in Casual apps.
    case slang
    /// `## Replacements`: always write one thing for another.
    case swaps

    var heading: String {
        switch self {
        case .names: return "## Words"
        case .slang: return "## Slang"
        case .swaps: return "## Replacements"
        }
    }

    /// The list a heading starts, or nil for any other heading.
    init?(headingTitle: String) {
        let title = headingTitle.lowercased()
        if title.hasPrefix("word") || title.hasPrefix("name") {
            self = .names
        } else if title.hasPrefix("slang") {
            self = .slang
        } else if title.hasPrefix("replacement") {
            self = .swaps
        } else {
            return nil
        }
    }
}

/// One name, slang word or swap.
public struct VocabularyEntry: Hashable, Sendable {
    public var list: VocabularyList
    /// How it should be written.
    public var text: String
    /// What the speech model writes instead. Optional for names and slang; a swap has exactly one.
    public var heard: [String]

    public init(_ list: VocabularyList, _ text: String, heard: [String] = []) {
        self.list = list
        self.text = text
        self.heard = heard
    }

    /// From two text boxes. Names and slang can be heard as several things, separated by commas.
    public init(_ list: VocabularyList, _ text: String, heardAs: String) {
        self =
            VocabularyEntry(
                list, text, heard: list == .swaps ? [heardAs] : heardAs.components(separatedBy: ",")
            ).cleaned
    }
}

/// One line of the vocabulary file and what it means.
///
/// Reading and editing the file both go through this, so they can't disagree about what a line is.
/// Putting `source` and `ending` of every line back together gives exactly the same file.
struct VocabularyLine {
    enum Meaning: Equatable {
        case blank
        case note
        case comment
        /// Starts a list, or ends one if it's some other heading.
        case heading(VocabularyList?)
        case entry(VocabularyEntry)
        /// Skipped, and why.
        case unusable(String)
    }

    var source: String
    /// The line break, or nothing on the last line.
    var ending: String
    /// Indentation and a list mark ("  - "), which editing the line keeps.
    var mark = ""
    var meaning: Meaning

    var entry: VocabularyEntry? {
        if case .entry(let entry) = meaning { return entry }
        return nil
    }

    static func read(_ markdown: String) -> [VocabularyLine] {
        var lines: [VocabularyLine] = []
        var list: VocabularyList?
        var inComment = false

        for (source, ending) in split(markdown) {
            var line = VocabularyLine(source: source, ending: ending, meaning: .blank)
            defer { lines.append(line) }
            let trimmed = source.trimmingCharacters(in: .whitespaces)

            if inComment || trimmed.hasPrefix("<!--") {
                line.meaning = .comment
                inComment = !trimmed.contains("-->")
                continue
            }
            if trimmed.hasPrefix("#") {
                list = VocabularyList(
                    headingTitle: trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces))
                line.meaning = .heading(list)
                continue
            }

            // Allow Markdown list syntax: "- word", "* word", "1. word".
            let mark = source.range(of: "^\\s*(?:(?:[-*•]|\\d+\\.)\\s+)?", options: .regularExpression)
            line.mark = mark.map { String(source[$0]) } ?? ""
            let body = source.dropFirst(line.mark.count).trimmingCharacters(in: .whitespaces)
            if body.isEmpty { continue }
            line.meaning = body.hasPrefix(">") ? .note : meaning(of: body, in: list)
        }
        return lines
    }

    private static func meaning(of body: String, in list: VocabularyList?) -> Meaning {
        guard let list else { return .unusable("It isn't under Words, Slang or Replacements.") }

        if list == .swaps {
            let parts = body.components(separatedBy: "->").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, !parts[0].isEmpty else { return .unusable("Write it like this: heard -> written") }
            return .entry(VocabularyEntry(.swaps, parts[1], heard: [parts[0]]))
        }

        let parts = body.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let text = parts[0]
        if text.isEmpty { return .unusable("There's no word before the |") }
        // Also skips explanations ("Names, places, brands. Used in every app.")
        if text.contains(".") || text.contains(":") { return .unusable("It can't contain a period or colon.") }
        if text.count > 40 { return .unusable("It's longer than 40 characters.") }
        let heard = parts.dropFirst().flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return .entry(VocabularyEntry(list, text, heard: heard))
    }

    /// Splits at any kind of line break, keeping each one so the file can be put back together.
    private static func split(_ text: String) -> [(source: String, ending: String)] {
        var result: [(String, String)] = []
        var source = String.UnicodeScalarView()
        let scalars = text.unicodeScalars
        var i = scalars.startIndex
        while i < scalars.endIndex {
            let scalar = scalars[i]
            i = scalars.index(after: i)
            guard CharacterSet.newlines.contains(scalar) else {
                source.append(scalar)
                continue
            }
            var ending = String(scalar)
            if scalar == "\r", i < scalars.endIndex, scalars[i] == "\n" {
                ending = "\r\n"
                i = scalars.index(after: i)
            }
            result.append((String(source), ending))
            source = String.UnicodeScalarView()
        }
        if !source.isEmpty { result.append((String(source), "")) }
        return result
    }
}
