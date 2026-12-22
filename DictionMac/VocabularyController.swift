import AppKit
import DictationCore

/// Your words, names and swaps: the vocabulary file plus (optionally) names from Contacts.
@MainActor
final class VocabularyController: ObservableObject {
    /// Called whenever the terms the speech model should listen for change.
    var onChange: (() -> Void)?

    @Published private(set) var contactNameCount = 0
    @Published private(set) var contactsDenied = false
    /// "12 words · 3 slang", for the menu.
    @Published private(set) var summary = ""

    /// Terms to listen for in every app, and in Casual apps.
    var standardTerms: [Vocabulary.Term] { store.vocabulary.words + contacts.names }
    var casualTerms: [Vocabulary.Term] { standardTerms + store.vocabulary.slang }

    private(set) var standardReplacer = VocabularyReplacer([])
    private(set) var casualReplacer = VocabularyReplacer([])

    private let store = VocabularyStore()
    private let contacts = ContactsNameSource()
    private let settings: AppSettings

    init(settings: AppSettings) {
        self.settings = settings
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

        var parts = ["\(vocabulary.words.count) words", "\(vocabulary.slang.count) slang"]
        if !vocabulary.replacements.isEmpty { parts.append("\(vocabulary.replacements.count) replacements") }
        summary = parts.joined(separator: " · ")

        onChange?()
    }

    // MARK: - Quick fixes

    enum FixKind { case name, word }

    /// "It wrote X, I meant Y". `lastDictation` is shown as a reminder.
    func fixName(lastDictation: String?) {
        // Let the menu finish closing before showing a window.
        DispatchQueue.main.async { [weak self] in self?.presentFix(.name, lastDictation: lastDictation) }
    }

    func fixWord(lastDictation: String?) {
        DispatchQueue.main.async { [weak self] in self?.presentFix(.word, lastDictation: lastDictation) }
    }

    private func presentFix(_ kind: FixKind, lastDictation: String?, heard: String = "", meant: String = "") {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = kind == .name ? "Fix a Name" : "Fix a Word"
        var info =
            kind == .name
            ? "Type what DictionApp wrote and the name you meant. It's corrected from your next dictation on, in every app."
            : "Paste the wrong word or phrase and how it should be spelled. It's swapped from your next dictation on, in every app."
        if let lastDictation {
            info += "\n\nLast dictation: \u{201C}\(lastDictation.prefix(140))\u{201D}"
        }
        alert.informativeText = info

        let heardField = NSTextField(string: heard)
        heardField.placeholderString = kind == .name ? "e.g. Sharav" : "e.g. gonna"
        let meantField = NSTextField(string: meant)
        meantField.placeholderString = kind == .name ? "e.g. Shaarav" : "e.g. going to"
        let form = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 60))
        let labels = kind == .name ? ("It wrote:", "You meant:") : ("Wrong:", "Should be:")
        for (row, (label, field)) in [(labels.0, heardField), (labels.1, meantField)].enumerated() {
            let y = CGFloat(row == 0 ? 34 : 2)
            let labelView = NSTextField(labelWithString: label)
            labelView.frame = NSRect(x: 0, y: y + 3, width: 80, height: 18)
            field.frame = NSRect(x: 84, y: y, width: 216, height: 24)
            form.addSubview(labelView)
            form.addSubview(field)
        }
        heardField.nextKeyView = meantField
        alert.accessoryView = form
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = heardField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newHeard = heardField.stringValue, newMeant = meantField.stringValue

        let problem =
            kind == .name
            ? Vocabulary.correctionProblem(heard: newHeard, meant: newMeant)
            : Vocabulary.replacementProblem(heard: newHeard, written: newMeant)
        if let problem {
            let warning = NSAlert()
            warning.messageText = problem
            warning.runModal()
            presentFix(kind, lastDictation: lastDictation, heard: newHeard, meant: newMeant)
            return
        }
        do {
            if kind == .name {
                try store.addCorrection(heard: newHeard, meant: newMeant)
            } else {
                try store.addReplacement(heard: newHeard, written: newMeant)
            }
        } catch {
            let failure = NSAlert(error: error)
            failure.runModal()
        }
    }
}
