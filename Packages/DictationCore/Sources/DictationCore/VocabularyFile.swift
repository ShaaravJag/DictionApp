import Foundation

/// Reads and edits the vocabulary file on disk.
public struct VocabularyFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Writes the starter file if there's none yet.
    public func createIfNeeded() throws {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Vocabulary.template.write(to: url, atomically: true, encoding: .utf8)
    }

    /// The text of the file, or nothing if it was deleted.
    /// Throws if it's there but can't be read: that doesn't mean your vocabulary is empty.
    public func read() throws -> String {
        guard FileManager.default.fileExists(atPath: url.path) else { return "" }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// What a saved change did, so it can be undone.
    public struct Saved: Sendable {
        let before: String
        let after: String
    }

    /// Makes a change to the file as it is now. Returns nil if there was nothing to change.
    /// Throws, leaving the file alone, if it can't be read or the change can't be saved safely.
    @discardableResult
    public func apply(_ change: VocabularyChange) throws -> Saved? {
        try createIfNeeded()
        let before = try read()
        let after = try change.applied(to: before)
        guard after != before else { return nil }
        try after.write(to: url, atomically: true, encoding: .utf8)
        return Saved(before: before, after: after)
    }

    /// Puts the file back as it was before `saved`, unless it has been edited since.
    public func undo(_ saved: Saved) throws {
        guard try read() == saved.after else {
            throw VocabularyEditError("The vocabulary file has changed since then, so that can't be undone.")
        }
        try saved.before.write(to: url, atomically: true, encoding: .utf8)
    }
}
