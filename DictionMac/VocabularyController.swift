import Foundation
import DictationCore

/// Your words, names and swaps: the vocabulary file plus (optionally) names from Contacts.
@MainActor
final class VocabularyController: ObservableObject {
    /// Called whenever the terms the speech model should listen for change.
    var onChange: (() -> Void)?

    @Published private(set) var contactNameCount = 0
    @Published private(set) var contactsDenied = false
    /// What's in the vocabulary file, for the Words & Names window.
    @Published private(set) var overview = VocabularyOverview(markdown: "")
    /// Set while the vocabulary file can't be read.
    @Published private(set) var fileProblem: String?

    /// Terms to listen for in every app, and in Casual apps.
    var standardTerms: [Vocabulary.Term] { store.vocabulary.words + contacts.names }
    var casualTerms: [Vocabulary.Term] { standardTerms + store.vocabulary.slang }

    private(set) var standardReplacer = VocabularyReplacer([])
    private(set) var casualReplacer = VocabularyReplacer([])

    private let store: VocabularyStore
    private let contacts = ContactsNameSource()
    private let settings: AppSettings

    init(settings: AppSettings, store: VocabularyStore? = nil) {
        self.settings = settings
        self.store = store ?? VocabularyStore()
        settings.onUseContactNamesChange = { [weak self] in self?.applyContactsSetting() }
    }

    func start() {
        store.onChange = { [weak self] _ in self?.rebuild() }
        contacts.onChange = { [weak self] _ in self?.rebuild() }
        store.start()
        if settings.useContactNames { applyContactsSetting() }
    }

    func openFile() {
        store.openInEditor()
    }

    /// Saves a change to the vocabulary file. Returns nil if there was nothing to change.
    func apply(_ change: VocabularyChange) throws -> VocabularyFile.Saved? {
        try store.apply(change)
    }

    func undo(_ saved: VocabularyFile.Saved) throws {
        try store.undo(saved)
    }

    private func applyContactsSetting() {
        if settings.useContactNames {
            Task {
                let granted = await contacts.enable()
                contactsDenied = !granted
                if !granted { settings.useContactNames = false }
            }
        } else {
            contacts.disable()
        }
    }

    /// Rebuilds everything that depends on the vocabulary file or contact names.
    private func rebuild() {
        let vocabulary = store.vocabulary
        standardReplacer = VocabularyReplacer(vocabulary.textReplacements(casual: false))
        casualReplacer = VocabularyReplacer(vocabulary.textReplacements(casual: true))
        ProperNouns.setCustomNames(standardTerms.map(\.text))
        contactNameCount = contacts.names.count

        overview = store.overview
        fileProblem = store.problem

        onChange?()
    }
}
