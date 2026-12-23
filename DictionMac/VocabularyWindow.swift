import AppKit
import Combine
import DictationCore
import SwiftUI

/// The Words & Names window: opens from the menu, in front of what you were doing.
@MainActor
final class VocabularyWindow: NSObject, NSWindowDelegate {
    private let editor: VocabularyEditor
    private let vocabulary: VocabularyController
    private var window: NSWindow?
    /// The app you were in, to go back to when the window closes.
    private var previousApp: NSRunningApplication?

    init(vocabulary: VocabularyController, lastDictation: AnyPublisher<String?, Never>) {
        self.vocabulary = vocabulary
        editor = VocabularyEditor(vocabulary: vocabulary)
        lastDictation.map { HeardWords($0 ?? "") }.assign(to: &editor.$lastDictation)
    }

    func show() {
        let front = NSWorkspace.shared.frontmostApplication
        if front != .current { previousApp = front }

        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible, !window.isMiniaturized { editor.startOver() }
        // Plain activate() is only a request, and macOS turns it down for a menu bar app:
        // the window opened behind other apps, without the keyboard.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = VocabularyNSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Words & Names"
        let content = NSHostingView(rootView: VocabularyView(editor: editor, vocabulary: vocabulary))
        content.sizingOptions = []  // the window decides the size, not the length of the list
        window.contentView = content
        window.contentMinSize = NSSize(width: 440, height: 420)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("VocabularyWindow")
        return window
    }

    func windowWillClose(_ notification: Notification) {
        guard NSApp.isActive, let previousApp, !previousApp.isTerminated else { return }
        NSApp.yieldActivation(to: previousApp)
        previousApp.activate(from: .current)
    }
}

private final class VocabularyNSWindow: NSWindow {
    /// Turns off macOS text replacement in the text boxes: it made "omw" into "On my way!".
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let changed = super.makeFirstResponder(responder)
        (firstResponder as? NSTextView)?.isAutomaticTextReplacementEnabled = false
        return changed
    }

    /// A menu bar app gets ⌘C, ⌘V and the rest from SwiftUI, but not ⌘W.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
            event.charactersIgnoringModifiers == "w"
        else { return false }
        performClose(nil)
        return true
    }
}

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
    @Published fileprivate(set) var lastDictation = HeardWords("")

    private let vocabulary: VocabularyController

    init(vocabulary: VocabularyController) {
        self.vocabulary = vocabulary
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
