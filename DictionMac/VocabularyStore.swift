import AppKit
import DictationCore
import OSLog

/// Your vocabulary file: ~/Library/Application Support/DictionApp/Vocabulary.md.
/// Created from a template on first launch and reloaded whenever you save it.
@MainActor
final class VocabularyStore {
    nonisolated static let fileURL: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("DictionApp", isDirectory: true)
            .appendingPathComponent("Vocabulary.md")
    }()

    /// Called with the parsed file whenever its contents change.
    var onChange: ((Vocabulary) -> Void)?
    private(set) var vocabulary = Vocabulary()
    private(set) var overview = VocabularyOverview(markdown: "")
    /// Set while the file can't be read.
    private(set) var problem: String?

    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "vocabulary")
    private let file: VocabularyFile
    private var lastContents: String?
    private var folderWatcher: DispatchSourceFileSystemObject?
    private var fileWatcher: DispatchSourceFileSystemObject?
    private var pendingReload: DispatchWorkItem?

    init(url: URL = VocabularyStore.fileURL) {
        file = VocabularyFile(url: url)
    }

    func start() {
        createFileIfNeeded()
        reload()
        watchFolder()
        watchFile()
    }

    /// Opens the file in your default Markdown editor, or TextEdit if there isn't one.
    func openInEditor() {
        createFileIfNeeded()
        let url = file.url
        if NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
        } else if let textEdit = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") {
            NSWorkspace.shared.open([url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Saves "it wrote `heard`, I meant `meant`" under Words and applies it right away.
    func addCorrection(heard: String, meant: String) throws {
        try file.apply(.add(VocabularyEntry(.names, meant, heard: [heard])))
        logger.info("Saved a name correction")
        reload()
    }

    /// Saves "always write `written` instead of `heard`" under Replacements and applies it right away.
    func addReplacement(heard: String, written: String) throws {
        try file.apply(.add(VocabularyEntry(.swaps, written, heard: [heard])))
        logger.info("Saved a word fix")
        reload()
    }

    /// Makes a change and uses it right away. Returns nil if there was nothing to change.
    func apply(_ change: VocabularyChange) throws -> VocabularyFile.Saved? {
        let saved = try file.apply(change)
        if saved != nil { logger.info("Saved a vocabulary change") }
        reload()
        return saved
    }

    func undo(_ saved: VocabularyFile.Saved) throws {
        try file.undo(saved)
        reload()
    }

    private func createFileIfNeeded() {
        do {
            try file.createIfNeeded()
        } catch {
            logger.error("Couldn't create vocabulary file: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func reload() {
        let contents: String
        do {
            contents = try file.read()
        } catch {
            // Keep using the words we have.
            logger.error("Couldn't read vocabulary file: \(error.localizedDescription, privacy: .public)")
            problem = "Can't read the vocabulary file. DictionApp is using the words it already had."
            onChange?(vocabulary)
            return
        }
        guard contents != lastContents || problem != nil else { return }
        problem = nil
        lastContents = contents
        vocabulary = Vocabulary.parse(markdown: contents)
        overview = VocabularyOverview(markdown: contents)
        logger.info(
            "Vocabulary loaded: \(self.vocabulary.words.count) words, \(self.vocabulary.slang.count) slang, \(self.vocabulary.replacements.count) replacements"
        )
        onChange?(vocabulary)
    }

    /// Editors either rewrite the file in place or save a new copy and swap it in,
    /// so watch both the file and its folder.
    private func scheduleReload() {
        pendingReload?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.reload()
            self?.watchFile()  // the file may be a new one now
        }
        pendingReload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func watchFolder() {
        folderWatcher = makeWatcher(for: file.url.deletingLastPathComponent(), events: .write)
    }

    private func watchFile() {
        fileWatcher?.cancel()
        fileWatcher = makeWatcher(for: file.url, events: [.write, .extend, .delete, .rename])
    }

    private func makeWatcher(for url: URL, events: DispatchSource.FileSystemEvent) -> DispatchSourceFileSystemObject? {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: events, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.scheduleReload() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }
}
