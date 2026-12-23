import AppKit
import Combine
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
        editor = VocabularyEditor(vocabulary: vocabulary, lastDictation: lastDictation)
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
