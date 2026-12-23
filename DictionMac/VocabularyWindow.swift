import AppKit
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

    init(vocabulary: VocabularyController) {
        self.vocabulary = vocabulary
        editor = VocabularyEditor(vocabulary: vocabulary)
    }

    func show() {
        let front = NSWorkspace.shared.frontmostApplication
        if front != .current { previousApp = front }

        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible { editor.startOver() }
        // Plain activate() is only a request, and macOS turns it down for a menu bar app:
        // the window opened behind other apps, without the keyboard.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = ClosableWindow(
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

/// A menu bar app gets ⌘C, ⌘V and the rest from SwiftUI, but not ⌘W.
private final class ClosableWindow: NSWindow {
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
    /// Goes up when the cursor should go back to the first box.
    @Published private(set) var focusRequests = 0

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
        make(
            change, done: "Saved “\(entry.text)”. It works from your next dictation.",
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
            clear()
            message = Message(text: "Undone.")
        }
    }

    private func make(_ change: VocabularyChange, done: String, nothingToDo: String = "") {
        attempt {
            let saved = try vocabulary.apply(change)
            clear()
            if let saved { lastChange = saved }
            message = Message(text: saved == nil ? nothingToDo : done)
        }
    }

    private func clear() {
        editing = nil
        text = ""
        heard = ""
        message = nil
        focusRequests += 1
    }

    private func attempt(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            message = Message(text: error.localizedDescription, isProblem: true)
        }
    }
}
