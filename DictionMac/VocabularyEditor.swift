import Combine
import DictationCore
import Foundation

/// What's typed into the window, and saving it.
@MainActor
final class VocabularyEditor: ObservableObject {
    struct Message: Equatable {
        var text: String
        var isProblem = false
    }

    /// Asks before saving a spelling that would change an everyday word.
    struct Warning {
        var text: String
        var change: VocabularyChange
    }

    enum Box { case text, heard }

    /// Where the cursor should go. `count` tells two requests for the same box apart.
    struct FocusRequest: Equatable {
        var box: Box
        var count = 0
    }

    @Published var list = VocabularyList.names {
        didSet { if list != oldValue { clear() } }
    }
    @Published var text = ""
    @Published var heard = ""
    /// The entry being changed, or nil when adding a new one.
    @Published private(set) var editing: VocabularyEntry?
    @Published private(set) var message: Message?
    /// The last change, while it can still be undone.
    @Published private(set) var lastChange: VocabularyFile.Saved?
    @Published private(set) var focusRequest = FocusRequest(box: .text)
    @Published var warning: Warning?
    /// The last dictation, to click the words that came out wrong.
    @Published private(set) var lastDictation = HeardWords("")

    private let vocabulary: VocabularyController

    init(vocabulary: VocabularyController, lastDictation: AnyPublisher<String?, Never>) {
        self.vocabulary = vocabulary
        lastDictation.map { HeardWords($0 ?? "") }.assign(to: &$lastDictation)
    }

    /// The window was opened again.
    func startOver() {
        clear()
        lastChange = nil
    }

    func save() {
        let entry = VocabularyEntry(list, text, heardAs: heard)
        let change = editing.map { VocabularyChange.replace($0, with: entry) } ?? .add(entry)
        if let problem = entry.problem {
            message = Message(text: problem, isProblem: true)
            return
        }
        Task {
            let everyday = await entry.everydaySpellings(
                notIn: vocabulary.overview.entries, ProperNouns.isCommonWord)
            // Return pressed twice, or something else picked meanwhile: this save is out of date.
            guard entry == VocabularyEntry(list, text, heardAs: heard) else { return }
            if everyday.isEmpty {
                save(entry, change)
            } else {
                let words = everyday.map { "“\($0)”" }.joined(separator: " and ")
                let place = list == .slang ? " in Casual apps" : ""
                warning = Warning(
                    text: "Every \(words) you say\(place) will be written as “\(entry.text)”.", change: change)
            }
        }
    }

    func saveAnyway(_ warning: Warning) {
        if case .add(let entry) = warning.change { save(entry, warning.change) }
        if case .replace(_, let entry) = warning.change { save(entry, warning.change) }
    }

    /// Clicked a word in the last dictation: it goes in the box for what was heard.
    func click(_ word: Int) {
        heard = lastDictation.click(word, in: heard, of: list)
        message = nil
        focus(.text)
    }

    private func save(_ entry: VocabularyEntry, _ change: VocabularyChange) {
        make(
            change,
            done: list == .slang
                ? "Saved “\(entry.text)”. It works from your next dictation in a Casual app."
                : "Saved “\(entry.text)”. It works from your next dictation.",
            nothingToDo: "“\(entry.text)” is already in the list.")
    }

    func edit(_ entry: VocabularyEntry) {
        clear()
        editing = entry
        text = entry.text
        heard = entry.heard.joined(separator: ", ")
    }

    func cancelEditing() {
        clear()
    }

    func delete(_ entry: VocabularyEntry) {
        make(.remove(entry), done: "Deleted “\(entry.list == .swaps ? entry.heard[0] : entry.text)”.")
    }

    func undo() {
        guard let lastChange else { return }
        attempt {
            self.lastChange = nil
            try vocabulary.undo(lastChange)
            if editing != nil { clear() }
            message = Message(text: "Undone.")
        }
    }

    private func make(_ change: VocabularyChange, done: String, nothingToDo: String = "") {
        attempt {
            let saved = try vocabulary.apply(change)
            // Deleting a row leaves a new word you're halfway through typing.
            if case .remove = change, editing == nil {} else { clear() }
            if let saved { lastChange = saved }
            message = Message(text: saved == nil ? nothingToDo : done)
        }
    }

    private func clear() {
        editing = nil
        text = ""
        heard = ""
        message = nil
        lastDictation.pickNone()
        focus(list == .swaps ? .heard : .text)
    }

    private func focus(_ box: Box) {
        focusRequest = FocusRequest(box: box, count: focusRequest.count + 1)
    }

    private func attempt(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            message = Message(text: error.localizedDescription, isProblem: true)
        }
    }
}
