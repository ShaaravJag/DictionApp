import AppKit
import DictationCore
import SwiftUI

@main
struct DictionMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller = AppController.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller, settings: controller.settings)
        } label: {
            Image(systemName: controller.menuBarSymbol)
        }
        .menuBarExtraStyle(.menu)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { AppController.shared.start() }
    }

    /// Quitting while a meeting is recording or being saved finishes the transcript first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            let controller = AppController.shared
            guard controller.meetings.isActive else { return .terminateNow }
            Task { @MainActor in
                await controller.meetings.stop()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppController.shared.shutdown() }
    }
}

private struct MenuContent: View {
    @ObservedObject var controller: AppController
    @ObservedObject var settings: AppSettings

    var body: some View {
        Text(controller.statusText)

        if controller.dictationKeyBlocked, let app = controller.permissions.secureInputApp {
            Text("It has Secure Input on (a password field), which hides keys from other apps.")
            Text("Click out of the password field, or quit and reopen \(app).")
            Text("Or pick Fn / Globe as the Dictation Key, which usually still works.")
        }

        if !controller.permissions.microphoneGranted {
            Button("Grant Microphone Access…") { Permissions.openMicrophoneSettings() }
        }
        if !controller.permissions.accessibilityGranted {
            Button("Grant Accessibility Access…") {
                Permissions.promptAccessibility()
                Permissions.openAccessibilitySettings()
            }
        }

        Divider()

        Picker("Microphone", selection: $settings.inputDeviceUID) {
            Text("System Default").tag(String?.none)
            ForEach(settings.inputDevices) { Text($0.name).tag(String?.some($0.uid)) }
        }
        if let note = settings.micFallbackNote {
            Text(note)
        }
        Toggle("Include Computer Audio", isOn: $settings.includeComputerAudio)

        Divider()

        if controller.meetings.current != nil {
            Button("Stop Meeting Transcript (\(controller.meetings.clockText))") {
                controller.toggleMeeting()
            }
            if controller.meetings.isMissingComputerAudio {
                Text("Not hearing your computer's audio, so only your mic is transcribed.")
                Button("Allow System Audio Recording…") { Permissions.openSystemAudioSettings() }
            }
            Text("Let people know you're recording.")
        } else {
            Button(controller.meetings.isSaving ? "Saving Meeting Transcript…" : "Start Meeting Transcript") {
                controller.toggleMeeting()
            }
            .disabled(controller.meetings.isSaving)
        }
        if controller.meetings.lastTranscript != nil {
            Button("Copy Last Meeting Transcript") { controller.meetings.copyLastTranscript() }
        }
        Button("Open Meetings Folder") { controller.meetings.openFolder() }

        Divider()

        if controller.dictation.canRetry {
            Button("Retry Last Dictation") { controller.dictation.retryLastDictation() }
        }
        if let last = controller.dictation.lastTranscript {
            Text("Last: \(last.count > 60 ? String(last.prefix(60)) + "…" : last)")
            if let timing = controller.dictation.lastTiming {
                Text(timing)
            }
            Button("Paste Last Dictation") { controller.dictation.pasteLastTranscript() }
            Button("Copy Last Dictation") { controller.dictation.copyLastTranscript() }
        }
        if controller.dictation.canRetry || controller.dictation.lastTranscript != nil {
            Divider()
        }

        Picker("Dictation Key", selection: $settings.trigger) {
            ForEach(HotkeyTrigger.allCases) { Text($0.displayName).tag($0) }
        }
        Picker("Speech Model", selection: $settings.model) {
            ForEach(ParakeetModel.allCases) { Text($0.displayName).tag($0) }
        }
        Toggle("Remove Filler Words", isOn: $settings.removeFillers)
        Toggle("Spoken Punctuation (say \"comma\", \"new line\"…)", isOn: $settings.spokenPunctuation)
        Toggle("Numbers as Digits (six → 6, three a m → 3am)", isOn: $settings.numbersAsDigits)
        Toggle("Smart Spacing & Capitalization", isOn: $settings.smartSpacing)
        Toggle("Play Sounds", isOn: $settings.playSounds)

        Divider()

        if let app = controller.currentApp {
            Picker("Writing Style in \(app.name)", selection: styleBinding(for: app.bundleID)) {
                ForEach(WritingStyle.allCases) { Text($0.displayName).tag($0) }
            }
        }
        let others = controller.customizedApps.filter { $0.bundleID != controller.currentApp?.bundleID }
        if !others.isEmpty {
            Menu("Other Apps with Custom Styles") {
                ForEach(others, id: \.bundleID) { app in
                    Picker(app.name, selection: styleBinding(for: app.bundleID)) {
                        ForEach(WritingStyle.allCases) { Text($0.displayName).tag($0) }
                    }
                }
            }
        }

        Divider()

        Button("Fix a Word…") { controller.vocabulary.fixWord(lastDictation: controller.dictation.lastTranscript) }
        Button("Fix a Name…") { controller.vocabulary.fixName(lastDictation: controller.dictation.lastTranscript) }
        Button("Open Vocabulary File… (\(controller.vocabulary.summary))") { controller.vocabulary.openFile() }
        Toggle(
            settings.useContactNames && controller.vocabulary.contactNameCount > 0
                ? "Use Contact Names (\(controller.vocabulary.contactNameCount) names)"
                : "Use Contact Names",
            isOn: $settings.useContactNames
        )
        if controller.vocabulary.contactsDenied {
            Button("Contacts Access Is Off. Open Settings…") { Permissions.openContactsSettings() }
        }

        Divider()

        Toggle("Launch at Login", isOn: $settings.launchAtLogin)

        Divider()

        Text("Hold \(settings.trigger.shortName) to talk · double-tap for hands-free · Esc cancels")

        Divider()

        Button("Quit DictionApp") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func styleBinding(for bundleID: String) -> Binding<WritingStyle> {
        Binding(
            get: { settings.style(for: bundleID) },
            set: { settings.setStyle($0, for: bundleID) }
        )
    }
}
