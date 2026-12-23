import Foundation

/// Why a change wasn't saved, in words to show as they are.
public struct VocabularyEditError: LocalizedError, Equatable {
    public let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

/// Everything in the vocabulary file, for showing it as lists.
public struct VocabularyOverview: Equatable, Sendable {
    /// A line that's skipped because it doesn't fit the format.
    public struct UnusableLine: Equatable, Sendable {
        /// Counted from 1, as text editors do.
        public let number: Int
        public let text: String
        public let reason: String
    }

    public let entries: [VocabularyEntry]
    public let unusable: [UnusableLine]

    public init(markdown: String) {
        let lines = VocabularyLine.read(markdown)
        entries = lines.compactMap(\.entry)
        unusable = lines.enumerated().compactMap { i, line in
            guard case .unusable(let reason) = line.meaning else { return nil }
            return UnusableLine(
                number: i + 1, text: line.source.trimmingCharacters(in: .whitespaces), reason: reason)
        }
    }
}

extension VocabularyEntry {
    /// New spellings that are everyday words by themselves, like "for": every one you say would change.
    /// Swaps don't count, because always changing it is what a swap is for.
    public func everydaySpellings(
        notIn entries: [VocabularyEntry], _ isEverydayWord: (String) async -> Bool
    ) async -> [String] {
        guard list != .swaps else { return [] }
        let known = entries.filter { $0.list == list }.flatMap(\.heard)
        var result: [String] = []
        for spelling in cleaned.heard
        where !spelling.contains(" ") && !known.contains(where: spelling.isSameWord) {
            if await isEverydayWord(spelling) { result.append(spelling) }
        }
        return result
    }
}

extension VocabularyEntry {
    /// Without stray spaces, empty or repeated spellings, or (for names and slang) a spelling
    /// that only differs in capitals: having the word in the list already fixes those.
    var cleaned: VocabularyEntry {
        let trim = { (text: String) in text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var result = VocabularyEntry(list, trim(text))
        for spelling in heard.map(trim) where !spelling.isEmpty {
            if list != .swaps, spelling.isSameWord(as: result.text) { continue }
            if !result.heard.contains(where: spelling.isSameWord) { result.heard.append(spelling) }
        }
        return result
    }

    /// How the entry is written in the file.
    var line: String {
        switch list {
        case .names, .slang: return heard.isEmpty ? text : "\(text) | \(heard.joined(separator: ", "))"
        case .swaps: return "\(heard.first ?? "") -> \(text)"
        }
    }

    /// Whether the two would be the same line in the list: the same word, or a swap for the same thing.
    func isSameEntry(as other: VocabularyEntry) -> Bool {
        guard list == other.list else { return false }
        guard list == .swaps else { return text.isSameWord(as: other.text) }
        return (heard.first ?? "").isSameWord(as: other.heard.first ?? "")
    }

    /// Why this can't be saved, or nil if it's fine.
    public var problem: String? {
        let entry = cleaned
        if list == .swaps {
            if entry.text.isEmpty || entry.heard.isEmpty { return "Fill in both boxes." }
            if entry.heard == [entry.text] { return "Both boxes are the same." }
            if (entry.heard + [entry.text]).contains(where: { $0.contains("->") }) {
                return "Neither box can contain ->"
            }
        } else {
            if entry.text.isEmpty { return "Type a word first." }
            if entry.text.contains(where: { ".:|".contains($0) }) {
                return "Names and slang can't contain a period, a colon or |."
            }
            if entry.text.count > 40 { return "That's too long. 40 characters is the most." }
        }
        // The real test: would the file read it back as this, and not as a heading, note or list item?
        let read = VocabularyLine.read("\(list.heading)\n\(entry.line)")
        if read.count != 2 { return "Keep each box to one line." }
        return read[1].entry == entry && read[1].mark.isEmpty
            ? nil : "That can't start with #, >, <!-- or a list mark like - or 1."
    }
}

extension String {
    fileprivate func isSameWord(as other: String) -> Bool {
        caseInsensitiveCompare(other) == .orderedSame
    }
}

/// One change to the vocabulary file.
public enum VocabularyChange: Equatable, Sendable {
    /// Adds an entry. If the word is already there, adds the new spellings to it instead.
    case add(VocabularyEntry)
    case replace(VocabularyEntry, with: VocabularyEntry)
    case remove(VocabularyEntry)

    /// The file with this change made to one line and every other line left as it was.
    /// Throws if the result wouldn't read back as exactly this change.
    func applied(to markdown: String) throws -> String {
        var lines = VocabularyLine.read(markdown)
        /// What the file must say afterwards, by line, so it can be checked.
        var expected = lines.map(\.entry)

        /// Each spelling can only become one thing, so a second entry for it would never work.
        func checkSpellings(of entry: VocabularyEntry, replacing i: Int? = nil) throws {
            let already = i.flatMap { expected[$0]?.heard } ?? []
            for spelling in entry.heard where !already.contains(where: spelling.isSameWord) {
                for (j, other) in expected.enumerated() where j != i {
                    guard let other, other.heard.contains(where: spelling.isSameWord) else { continue }
                    throw VocabularyEditError(
                        "“\(spelling)” already becomes “\(other.text)”. Change that entry first.")
                }
            }
        }
        func rewrite(_ i: Int, as entry: VocabularyEntry) throws {
            if let problem = entry.problem { throw VocabularyEditError(problem) }
            try checkSpellings(of: entry, replacing: i)
            lines[i].source = lines[i].mark + entry.line
            expected[i] = entry
        }
        func find(_ entry: VocabularyEntry) throws -> Int {
            guard let i = expected.firstIndex(of: entry) else {
                throw VocabularyEditError("That entry was just changed somewhere else. Try again.")
            }
            return i
        }

        switch self {
        case .add(let new):
            let new = new.cleaned
            if let problem = new.problem { throw VocabularyEditError(problem) }
            if let i = expected.firstIndex(where: { $0?.isSameEntry(as: new) == true }), let old = expected[i] {
                let merged = old.adding(new)
                if merged == old { return markdown }
                try rewrite(i, as: merged)
            } else {
                try checkSpellings(of: new)
                Self.insert(new, into: &lines, expected: &expected)
            }

        case .replace(let old, let new):
            let i = try find(old)
            let new = new.cleaned
            if new == old { return markdown }
            if expected.indices.contains(where: { $0 != i && expected[$0]?.isSameEntry(as: new) == true }) {
                throw VocabularyEditError("That's already in the list.")
            }
            try rewrite(i, as: new)

        case .remove(let old):
            let i = try find(old)
            lines.remove(at: i)
            expected.remove(at: i)
        }

        let updated = lines.map { $0.source + $0.ending }.joined()
        guard VocabularyLine.read(updated).compactMap(\.entry) == expected.compactMap({ $0 }) else {
            throw VocabularyEditError(
                "Saving that would have changed something else in your vocabulary file, so nothing was saved.")
        }
        return updated
    }

    /// Adds a line at the end of the entry's list, or a new list at the end of the file.
    private static func insert(
        _ entry: VocabularyEntry, into lines: inout [VocabularyLine], expected: inout [VocabularyEntry?]
    ) {
        let lineBreak = lines.first { !$0.ending.isEmpty }?.ending ?? "\n"
        func insert(_ source: String, _ entry: VocabularyEntry? = nil, at i: Int) {
            lines.insert(VocabularyLine(source: source, ending: lineBreak, meaning: .blank), at: i)
            expected.insert(entry, at: i)
        }
        if let last = lines.indices.last, lines[last].ending.isEmpty { lines[last].ending = lineBreak }

        let start: Int
        if let heading = lines.firstIndex(where: { $0.meaning == .heading(entry.list) }) {
            start = heading
        } else {
            if let last = lines.last, last.meaning != .blank { insert("", at: lines.count) }
            start = lines.count
            insert(entry.list.heading, at: start)
        }

        // After the list's last line. Not inside a comment, which might never be closed.
        var last = start
        for i in lines.indices.dropFirst(start + 1) {
            if case .heading = lines[i].meaning { break }
            if lines[i].meaning != .blank, lines[i].meaning != .comment { last = i }
        }
        var next = last + 1
        if last == start || lines[last].meaning == .note {
            insert("", at: next)
            next += 1
        }
        insert(entry.line, entry, at: next)
        if next + 1 < lines.count, case .heading = lines[next + 1].meaning { insert("", at: next + 1) }
    }
}

extension VocabularyEntry {
    /// This entry after adding the same word again: any new spellings, or what a swap now writes.
    fileprivate func adding(_ new: VocabularyEntry) -> VocabularyEntry {
        list == .swaps ? new : VocabularyEntry(list, text, heard: heard + new.heard).cleaned
    }
}
