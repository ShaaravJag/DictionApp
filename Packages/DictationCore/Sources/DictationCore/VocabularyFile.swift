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

    /// Saves `change` applied to the file. Throws, leaving it alone, if it can't be read.
    public func edit(_ change: (String) -> String) throws {
        try createIfNeeded()
        let contents = try read()
        let updated = change(contents)
        guard updated != contents else { return }
        try updated.write(to: url, atomically: true, encoding: .utf8)
    }
}
