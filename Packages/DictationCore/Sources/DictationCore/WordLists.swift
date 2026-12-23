import Foundation

/// Tells everyday words from names, using the system word lists and a spell checker.
///
/// The spell checker alone accepts "john" and "chicago", so we also use the system
/// word list, where names appear only capitalized ("John") and common words only
/// lowercase ("station").
public final class WordLists: @unchecked Sendable {
    public static let systemFiles = ["/usr/share/dict/web2", "/usr/share/dict/propernames"]

    private let files: [String]
    private let isSpelledRight: @Sendable (String) -> Bool
    private var namesOnly: Set<String> = []
    private var allWords: Set<String>?
    private var custom: Set<String> = []
    private let lock = NSLock()  // guards the sets
    private let loadLock = NSLock()  // makes sure the word lists load once

    /// - Parameter isSpelledRight: the Mac's spell checker, given a lowercase word on the main thread.
    public init(files: [String] = systemFiles, isSpelledRight: @escaping @Sendable (String) -> Bool) {
        self.files = files
        self.isSpelledRight = isSpelledRight
    }

    /// Loads the word lists in the background at launch (~0.2 s, a few MB).
    public func preload() {
        DispatchQueue.global(qos: .utility).async { _ = self.dictionaryWords() }
    }

    /// Every word in the system word lists, lowercased. Loads them on first use; safe off the main thread.
    public func dictionaryWords() -> Set<String> {
        loadLock.lock()
        defer { loadLock.unlock() }
        if let words = lock.withLock({ allWords }) { return words }

        var lowercase = Set<String>()
        var capitalized = Set<String>()
        for path in files {
            guard let contents = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
            for line in contents.split(separator: "\n") {
                guard let first = line.first else { continue }
                if first.isUppercase { capitalized.insert(line.lowercased()) } else { lowercase.insert(String(line)) }
            }
        }
        let names = capitalized.subtracting(lowercase)
        let all = lowercase.union(capitalized)
        lock.withLock {
            namesOnly = names
            allWords = all
        }
        return all
    }

    /// Your vocabulary words and contact names, so they keep their capital mid-sentence.
    public func setCustomNames<S: Sequence>(_ names: S) where S.Element == String {
        let lowered = Set(names.filter { $0.first?.isUppercase == true }.map { $0.lowercased() })
        lock.withLock { custom = lowered }
    }

    /// A real everyday word ("coding", "for"), which the name matcher must never replace.
    /// Checks the system word list, then the spell checker (which knows forms like "coding").
    public func isCommonWord(_ word: String) async -> Bool {
        let lower = word.lowercased()
        guard lower.count > 1, lower.contains(where: \.isLetter) else { return false }
        if dictionaryWords().contains(lower) { return true }
        return await MainActor.run { isSpelledRight(lower) }
    }

    /// `word` is the word as dictated (e.g. "Sarah"). Main thread only (spell checker).
    public func isProperNoun(_ word: String) -> Bool {
        let lower = word.lowercased()
        if lock.withLock({ namesOnly.contains(lower) || custom.contains(lower) }) { return true }
        // Not a known word at all in lowercase ("sarah", "alex"): probably a name.
        return !isSpelledRight(lower)
    }
}
