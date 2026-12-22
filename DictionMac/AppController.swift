import AppKit
import Combine
import DictationCore
import OSLog
import ServiceManagement
import SwiftUI

/// Owns the whole dictation flow: hotkey → record → transcribe → format → paste.
@MainActor
final class AppController: ObservableObject {
    static let shared = AppController()

    enum Phase: Equatable {
        case loadingModel(Double)
        case idle
        case recording(handsFree: Bool)
        case transcribing
        case error(String)
    }

    // MARK: - Published state

    @Published private(set) var phase: Phase = .loadingModel(0)
    @Published private(set) var levels: [Float] = Array(repeating: 0, count: 16)
    @Published private(set) var lastTranscript: String?
    @Published private(set) var lastTiming: String?
    // MARK: - Parts

    let settings = AppSettings()
    let permissions = PermissionsMonitor()
    let vocabulary: VocabularyController
    private var forwarding: Set<AnyCancellable> = []

    /// macOS hides key presses like the 🎤 key while another app has Secure Input on.
    /// (Modifier triggers like Fn still get through.)
    var dictationKeyBlocked: Bool { settings.trigger == .dictationKey && permissions.secureInputApp != nil }

    // MARK: - Per-app writing styles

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

    static func appName(for bundleID: String) -> String {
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

    private let computerRecorder = SystemAudioRecorder()
    private var dictationHasComputerAudio = false

    // MARK: - Meeting Mode

    /// The meeting being recorded, if any. Push-to-talk is paused while it runs.
    @Published private(set) var meeting: MeetingRecorder?
    @Published private(set) var meetingElapsed: TimeInterval = 0
    @Published private(set) var meetingSaving = false
    /// Recording for a while but no computer audio yet: usually the permission is off.
    @Published private(set) var meetingMissingComputerAudio = false
    @Published private(set) var lastMeetingURL: URL?
    @Published private(set) var lastMeetingTranscript: String?
    private var meetingClock: Timer?

    static let meetingsFolder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DictionApp Meetings", isDirectory: true)

    func toggleMeeting() {
        if meeting != nil {
            Task { await stopMeeting() }
        } else {
            startMeeting()
        }
    }

    func startMeeting() {
        guard meeting == nil, !meetingSaving else { return }
        guard permissions.microphoneGranted else {
            showError("Microphone access is off. Open the menu bar icon to grant it.")
            return
        }
        switch phase {
        case .idle:
            break
        case .error:
            phase = .idle
            overlay.hide()
        case .loadingModel, .recording, .transcribing:
            NSSound.beep()  // model still loading, or mid-dictation
            return
        }

        let formatter = TextFormatter(
            removeFillers: settings.removeFillers,
            spokenPunctuation: false,  // people in meetings don't say "comma"
            automaticPunctuation: true,
            numbersAsDigits: settings.numbersAsDigits,
            isProperNoun: { ProperNouns.isProperNoun($0) }
        )
        let recorder = MeetingRecorder(
            transcriber: transcriber, replacer: vocabulary.standardReplacer, formatter: formatter,
            folder: Self.meetingsFolder,
            deviceUID: settings.inputDeviceUID, includeComputerAudio: settings.includeComputerAudio
        )
        do {
            try recorder.start()
        } catch {
            showError("Couldn't start the meeting transcript: \(error.localizedDescription)")
            return
        }
        meeting = recorder
        meetingElapsed = 0
        meetingMissingComputerAudio = recorder.wantsComputerAudio && !recorder.capturesComputerAudio
        play("Tink")
        meetingClock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let meeting = self.meeting else { return }
                self.meetingElapsed = meeting.elapsed
                self.meetingMissingComputerAudio =
                    meeting.wantsComputerAudio
                    && (!meeting.capturesComputerAudio || (meeting.elapsed > 20 && !meeting.hasHeardComputerAudio))
            }
        }
    }

    func stopMeeting() async {
        guard let recorder = meeting else { return }
        meetingClock?.invalidate()
        meetingClock = nil
        meeting = nil
        meetingSaving = true
        play("Pop")
        let markdown = await recorder.stop()
        lastMeetingTranscript = markdown
        lastMeetingURL = recorder.fileURL
        meetingSaving = false
        meetingMissingComputerAudio = false
    }

    func copyLastMeetingTranscript() {
        guard let lastMeetingTranscript else { return }
        inserter.copyToClipboard(lastMeetingTranscript)
    }

    func openMeetingsFolder() {
        if let lastMeetingURL, FileManager.default.fileExists(atPath: lastMeetingURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([lastMeetingURL])
        } else {
            try? FileManager.default.createDirectory(at: Self.meetingsFolder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(Self.meetingsFolder)
        }
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Collaborators

    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "controller")
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()
    private let inserter = TextInserter()
    private lazy var overlay = OverlayController(controller: self)
    private var transcriber: ParakeetTranscriber
    private var modelLoadTask: Task<Void, Never>?

    // Tap / double-tap detection
    private var pressedAt = Date.distantPast
    private var awaitingSecondTap = false
    private var tapTimeout: DispatchWorkItem?
    private static let tapThreshold: TimeInterval = 0.3
    private static let doubleTapWindow: TimeInterval = 0.35
    private static let minimumAudio: TimeInterval = 0.3

    private init() {
        vocabulary = VocabularyController(settings: settings)
        transcriber = ParakeetTranscriber(model: settings.model)
        // The menu shows settings and state together, so a change in either refreshes it.
        for part in [settings.objectWillChange, permissions.objectWillChange, vocabulary.objectWillChange] {
            part.sink { [weak self] in self?.objectWillChange.send() }.store(in: &forwarding)
        }
        settings.onTriggerChange = { [weak self] in self?.applyTrigger() }
        settings.onModelChange = { [weak self] in self?.loadModel() }
    }

    // MARK: - Lifecycle

    func start() {
        recorder.onLevel = { [weak self] level in
            DispatchQueue.main.async { self?.pushLevel(level) }
        }
        hotkey.onPress = { [weak self] in self?.handlePress() }
        hotkey.onRelease = { [weak self] in self?.handleRelease() }
        hotkey.onInterrupt = { [weak self] in self?.cancelRecording() }
        hotkey.onUserInput = { [weak self] in self?.inserter.forgetLastInsertion() }
        hotkey.onEscape = { [weak self] in
            guard let self, case .recording = self.phase else { return false }
            self.cancelRecording()
            return true
        }

        ProperNouns.preload()
        trackFrontmostApp()
        applyTrigger()
        loadModel()

        vocabulary.onChange = { [weak self] in self?.pushVocabulary() }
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
        recorder.stop()
        computerRecorder.stop()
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

    private func pushVocabulary() {
        let standard = vocabulary.standardTerms, casual = vocabulary.casualTerms
        let transcriber = self.transcriber
        Task {
            await transcriber.setCommonWordCheck { await ProperNouns.isCommonWord($0) }
            await transcriber.setVocabulary(standard: standard, casual: casual)
        }
    }

    private func loadModel() {
        modelLoadTask?.cancel()
        let transcriber = ParakeetTranscriber(model: settings.model)
        self.transcriber = transcriber
        pushVocabulary()
        phase = .loadingModel(0)
        modelLoadTask = Task { [weak self] in
            do {
                try await transcriber.prepare { fraction in
                    Task { @MainActor in
                        guard let self, case .loadingModel = self.phase else { return }
                        self.phase = .loadingModel(fraction)
                    }
                }
                guard !Task.isCancelled else { return }
                self?.phase = .idle
            } catch {
                guard !Task.isCancelled else { return }
                self?.logger.error("Model load failed: \(error.localizedDescription, privacy: .public)")
                self?.phase = .error("Couldn't load the speech model: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Hotkey handling

    private func handlePress() {
        // Push-to-talk is paused during a meeting (one mic capture, one model at a time).
        if meeting != nil || meetingSaving {
            NSSound.beep()
            return
        }

        // Second tap of a double-tap: keep the recording going, hands-free.
        if awaitingSecondTap {
            awaitingSecondTap = false
            tapTimeout?.cancel()
            phase = .recording(handsFree: true)
            return
        }

        switch phase {
        case .recording(handsFree: true):
            finishRecording()
        case .idle, .error:
            startRecording()
        case .loadingModel:
            NSSound.beep()
        case .recording(handsFree: false), .transcribing:
            break
        }
    }

    private func handleRelease() {
        guard case .recording(handsFree: false) = phase else { return }

        if Date().timeIntervalSince(pressedAt) < Self.tapThreshold {
            // Quick tap: wait briefly to see if it's a double-tap.
            awaitingSecondTap = true
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.awaitingSecondTap else { return }
                self.awaitingSecondTap = false
                self.cancelRecording()
            }
            tapTimeout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.doubleTapWindow, execute: work)
            return
        }

        finishRecording()
    }

    // MARK: - Recording

    private func startRecording() {
        guard permissions.microphoneGranted else {
            showError("Microphone access is off. Open the menu bar icon to grant it.")
            return
        }
        do {
            try recorder.start(deviceUID: settings.inputDeviceUID)
        } catch {
            showError(error.localizedDescription)
            return
        }
        dictationHasComputerAudio = false
        if settings.includeComputerAudio {
            do {
                try computerRecorder.start()
                dictationHasComputerAudio = true
            } catch {
                logger.error("Computer audio unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
        pressedAt = Date()
        if settings.smartSpacing { FocusedTextReader.prepareFrontmostApp() }
        levels = Array(repeating: 0, count: levels.count)
        phase = .recording(handsFree: false)
        overlay.show()
        play("Tink")
    }

    private func cancelRecording() {
        awaitingSecondTap = false
        tapTimeout?.cancel()
        guard case .recording = phase else { return }
        recorder.stop()
        if dictationHasComputerAudio { computerRecorder.stop() }
        dictationHasComputerAudio = false
        phase = .idle
        overlay.hide()
    }

    private func finishRecording() {
        let mic = recorder.stop()
        var audio = mic
        if dictationHasComputerAudio {
            let computer = computerRecorder.stop()
            dictationHasComputerAudio = false
            do {
                audio = try RecordedAudio.mixed(mic, computer)
            } catch {
                logger.error("Couldn't mix computer audio: \(error.localizedDescription, privacy: .public)")
            }
        }
        guard audio.duration >= Self.minimumAudio else {
            phase = .idle
            overlay.hide()
            return
        }

        phase = .transcribing
        play("Pop")
        let transcriber = self.transcriber
        let isProperNoun: ProperNounCheck = { ProperNouns.isProperNoun($0) }
        let targetBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let style = settings.style(for: targetBundleID)
        let formatter = TextFormatter(
            removeFillers: settings.removeFillers,
            spokenPunctuation: settings.spokenPunctuation,
            automaticPunctuation: style.usesAutomaticPunctuation,
            numbersAsDigits: settings.numbersAsDigits,
            isProperNoun: isProperNoun
        )
        let boost: VocabularyBoost = style == .casual ? .casual : .standard
        let replacer = style == .casual ? vocabulary.casualReplacer : vocabulary.standardReplacer
        let contextual =
            settings.smartSpacing
            ? ContextualFormatter(adjustsCapitalization: style.adjustsCapitalization, isProperNoun: isProperNoun)
            : nil
        let started = Date()

        Task {
            do {
                let raw = replacer.apply(try await transcriber.transcribe(audio, boost: boost))
                let formatted = formatter.formatDetailed(raw)
                var text = style.apply(formatted.text, keepFinalPunctuation: formatted.endsWithSpokenPunctuation)

                var snapshot = FocusedTextReader.read()
                if let contextual, !text.isEmpty {
                    var source = "accessibility"
                    let axBefore = snapshot.context.textBefore
                    // Nothing typed or clicked since our last paste into this field: we know exactly
                    // what's before the cursor, even in apps that hide their text.
                    if axBefore == nil || axBefore == "", let remembered = inserter.remembered(for: snapshot) {
                        snapshot.context.textBefore = remembered.textBefore
                        source = "memory"
                    } else if snapshot.context.isUnknown {
                        source = "unknown"
                    }
                    text = contextual.adapt(
                        text, to: snapshot.context, keepFinalPeriod: formatted.endsWithSpokenPunctuation)
                    logger.info("Insertion context from \(source, privacy: .public)")
                }
                let elapsed = Date().timeIntervalSince(started)
                lastTiming = String(format: "%.1fs audio → %.2fs to text", audio.duration, elapsed)
                logger.info(
                    "Transcribed \(audio.duration, format: .fixed(precision: 1))s in \(elapsed, format: .fixed(precision: 2))s"
                )

                if !text.isEmpty {
                    lastTranscript = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    inserter.insert(text, into: snapshot)
                }
                phase = .idle
                overlay.hide()
            } catch {
                logger.error("Transcription failed: \(error.localizedDescription, privacy: .public)")
                showError("Transcription failed: \(error.localizedDescription)")
            }
        }
    }

    private func showError(_ message: String) {
        phase = .error(message)
        overlay.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, case .error = self.phase else { return }
            self.phase = .idle
            self.overlay.hide()
        }
    }

    private func pushLevel(_ level: Float) {
        guard case .recording = phase else { return }
        levels.removeFirst()
        levels.append(level)
    }

    private func play(_ name: String) {
        guard settings.playSounds, let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.volume = 0.25
        sound.play()
    }

    // MARK: - Menu actions

    func copyLastTranscript() {
        guard let lastTranscript else { return }
        inserter.copyToClipboard(lastTranscript)
    }

    func pasteLastTranscript() {
        guard let lastTranscript else { return }
        // Let the menu close and focus return to the previous app first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.inserter.insert(lastTranscript)
        }
    }

    // MARK: - Display helpers

    var statusText: String {
        if meeting != nil { return "Recording meeting · \(Self.clock(meetingElapsed))" }
        if meetingSaving { return "Saving meeting transcript…" }
        switch phase {
        case .loadingModel(let fraction):
            return fraction > 0 && fraction < 1
                ? "Downloading speech model… \(Int(fraction * 100))%"
                : "Loading speech model…"
        case .idle:
            if !permissions.accessibilityGranted { return "Needs Accessibility permission" }
            if !permissions.microphoneGranted { return "Needs Microphone permission" }
            if dictationKeyBlocked, let app = permissions.secureInputApp { return "⚠️ \(app) is blocking the 🎤 key" }
            return "Ready: hold \(settings.trigger.shortName) to dictate"
        case .recording(let handsFree):
            return handsFree ? "Listening (hands-free)…" : "Listening…"
        case .transcribing:
            return "Transcribing…"
        case .error(let message):
            return message
        }
    }

    var menuBarSymbol: String {
        if meeting != nil { return "record.circle" }
        if meetingSaving { return "ellipsis.circle" }
        switch phase {
        case .recording: return "mic.fill"
        case .transcribing: return "ellipsis.circle"
        case .loadingModel: return "arrow.down.circle"
        case .error: return "exclamationmark.triangle"
        case .idle:
            return permissions.accessibilityGranted && permissions.microphoneGranted && !dictationKeyBlocked
                ? "waveform" : "exclamationmark.triangle"
        }
    }
}
