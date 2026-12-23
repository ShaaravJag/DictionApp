import AppKit
import Combine
import DictationCore
import OSLog

/// Creates the app's parts, connects them, and sums up their state for the menu.
@MainActor
final class AppController: ObservableObject {
    static let shared = AppController()

    let settings = AppSettings()
    let permissions = PermissionsMonitor()
    let vocabulary: VocabularyController
    let speech: SpeechEngine
    let meetings: MeetingController
    let dictation: DictationController
    private lazy var vocabularyWindow = VocabularyWindow(
        vocabulary: vocabulary, lastDictation: dictation.$lastTranscript.eraseToAnyPublisher())

    private let hotkey = HotkeyMonitor()
    private var forwarding: Set<AnyCancellable> = []
    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "controller")

    private init() {
        vocabulary = VocabularyController(settings: settings)
        speech = SpeechEngine(model: settings.model)
        meetings = MeetingController(settings: settings, vocabulary: vocabulary)
        dictation = DictationController(settings: settings, vocabulary: vocabulary, speech: speech)

        // The menu shows all of them together, so a change in any refreshes it.
        for part in [
            settings.objectWillChange, permissions.objectWillChange, vocabulary.objectWillChange,
            speech.objectWillChange, meetings.objectWillChange, dictation.objectWillChange,
        ] {
            part.sink { [weak self] in self?.objectWillChange.send() }.store(in: &forwarding)
        }
    }

    // MARK: - Lifecycle

    func start() {
        settings.onTriggerChange = { [weak self] in self?.applyTrigger() }
        settings.onModelChange = { [weak self] in
            guard let self else { return }
            self.speech.load(self.settings.model)
        }
        dictation.readiness = { [weak self] in self?.readiness ?? .busy }

        dictation.isHoldingModifier = { [weak self] in self?.hotkey.isHoldingModifier ?? false }

        hotkey.onPress = { [weak self] time in self?.dictation.press(at: time) }
        hotkey.onRelease = { [weak self] time in self?.dictation.release(at: time) }
        hotkey.onInterrupt = { [weak self] in self?.dictation.cancel() }
        hotkey.onEscape = { [weak self] in self?.dictation.cancel() ?? false }
        hotkey.onUserInput = { [weak self] in self?.dictation.userTyped() }

        ProperNouns.preload()
        trackFrontmostApp()
        applyTrigger()
        speech.load(settings.model)

        vocabulary.onChange = { [weak self] in
            guard let self else { return }
            self.speech.setVocabulary(
                standard: self.vocabulary.standardTerms, casual: self.vocabulary.casualTerms)
        }
        vocabulary.start()

        permissions.startWatchingKeys = { [weak self] in
            guard let self, self.hotkey.start() else { return false }
            self.logger.info("Hotkey monitor started")
            return true
        }
        permissions.start()
    }

    func shutdown() {
        hotkey.stop()
        dictation.shutdown()
        DictationKeyRemapper.disable()
    }

    private func applyTrigger() {
        hotkey.trigger = settings.trigger
        if settings.trigger == .dictationKey {
            DictationKeyRemapper.enable()
        } else {
            DictationKeyRemapper.disable()
        }
    }

    private static let microphoneOff = "Microphone access is off. Open the menu bar icon to grant it."

    /// Whether a dictation could start now. It's paused during a meeting: one mic capture, one model at a time.
    private var readiness: DictationFlow<DictationController.Clip, DictationController.Output>.Readiness {
        if meetings.isActive { return .busy }
        switch speech.state {
        case .loading: return .busy
        case .failed(let message): return .unavailable(message)
        case .ready: return permissions.microphoneGranted ? .ready : .unavailable(Self.microphoneOff)
        }
    }

    // MARK: - Words & Names

    func showVocabulary() {
        // Let the menu finish closing first.
        DispatchQueue.main.async { [weak self] in self?.vocabularyWindow.show() }
    }

    // MARK: - Meetings

    func toggleMeeting() {
        if meetings.current != nil {
            SoundEffect.finish.play(if: settings.playSounds)
            Task { await meetings.stop() }
            return
        }
        guard dictation.isIdle else {
            NSSound.beep()
            return
        }
        switch readiness {
        case .busy:
            NSSound.beep()
        case .unavailable(let message):
            dictation.showError(message)
        case .ready:
            do {
                try meetings.start(transcriber: speech.transcriber)
                SoundEffect.start.play(if: settings.playSounds)
            } catch {
                dictation.showError("Couldn't start the meeting transcript: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Apps

    struct AppInfo: Equatable {
        let bundleID: String
        let name: String
    }

    /// The app you were last in (the one dictation goes into), ignoring DictionApp itself.
    @Published private(set) var currentApp: AppInfo?

    /// Apps with a non-standard style, sorted by name, for the menu.
    var customizedApps: [AppInfo] {
        settings.appStyles.keys
            .map { AppInfo(bundleID: $0, name: Self.appName(for: $0)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func appName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "")
    }

    private func trackFrontmostApp() {
        let update: (NSRunningApplication?) -> Void = { [weak self] app in
            guard let self, let app, let bundleID = app.bundleIdentifier,
                bundleID != Bundle.main.bundleIdentifier
            else { return }
            self.currentApp = AppInfo(bundleID: bundleID, name: app.localizedName ?? Self.appName(for: bundleID))
        }
        update(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { update(app) }
        }
    }

    // MARK: - Status

    /// macOS hides key presses like the 🎤 key while another app has Secure Input on.
    /// (Modifier triggers like Fn still get through.)
    var dictationKeyBlocked: Bool { settings.trigger == .dictationKey && permissions.secureInputApp != nil }

    var statusText: String {
        if meetings.current != nil { return "Recording meeting · \(meetings.clockText)" }
        if meetings.isSaving { return "Saving meeting transcript…" }
        switch dictation.display {
        case .recording(let handsFree): return handsFree ? "Listening (hands-free)…" : "Listening…"
        case .transcribing: return "Transcribing…"
        case .error(let message): return message
        case .idle: break
        }
        switch speech.state {
        case .loading(let fraction):
            return fraction > 0 && fraction < 1
                ? "Downloading speech model… \(Int(fraction * 100))%"
                : "Loading speech model…"
        case .failed(let message): return message
        case .ready: break
        }
        if !permissions.accessibilityGranted { return "Needs Accessibility permission" }
        if !permissions.microphoneGranted { return "Needs Microphone permission" }
        if dictationKeyBlocked, let app = permissions.secureInputApp { return "⚠️ \(app) is blocking the 🎤 key" }
        return "Ready: hold \(settings.trigger.shortName) to dictate"
    }

    var menuBarSymbol: String {
        if meetings.current != nil { return "record.circle" }
        if meetings.isSaving { return "ellipsis.circle" }
        switch dictation.display {
        case .recording: return "mic.fill"
        case .transcribing: return "ellipsis.circle"
        case .error: return "exclamationmark.triangle"
        case .idle: break
        }
        switch speech.state {
        case .loading: return "arrow.down.circle"
        case .failed: return "exclamationmark.triangle"
        case .ready: break
        }
        return permissions.accessibilityGranted && permissions.microphoneGranted && !dictationKeyBlocked
            ? "waveform" : "exclamationmark.triangle"
    }
}
