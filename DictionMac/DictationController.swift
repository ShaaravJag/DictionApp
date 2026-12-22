import AppKit
import DictationCore
import OSLog

/// Carries out dictation: records, transcribes, formats and pastes.
/// `DictationFlow` decides what happens when; this does it.
@MainActor
final class DictationController: ObservableObject {
    /// What the floating pill and the menu show.
    enum Display: Equatable {
        case idle
        case recording(handsFree: Bool)
        case transcribing
        case error(String)
    }

    /// A recording, with the settings that applied when it was made.
    struct Clip {
        let audio: RecordedAudio
        let style: WritingStyle
        let formatter: TextFormatter
        let replacer: VocabularyReplacer
        /// Fits the text to what's around the cursor; nil when smart spacing is off.
        let contextual: ContextualFormatter?
        let finishedAt = Date()
    }

    /// Transcribed text, before it's fitted to what's around the cursor.
    struct Output {
        let text: String
        let endsWithSpokenPunctuation: Bool
        let clip: Clip
    }

    @Published private(set) var display = Display.idle
    @Published private(set) var lastTranscript: String?
    @Published private(set) var lastTiming: String?
    let meter = LevelMeter()

    /// Whether a new dictation may start (model loaded, microphone allowed, no meeting).
    var readiness: () -> DictationFlow<Clip, Output>.Readiness = { .ready }

    /// Whether a key is held that would turn our ⌘V into another shortcut.
    var isHoldingModifier: () -> Bool = { false }

    @Published private var flow = DictationFlow<Clip, Output>()
    private var error: String?
    private var errorTimeout: DispatchWorkItem?
    /// Clips are transcribed one after another.
    private var transcribing: Task<Void, Never>?
    /// Pastes also happen one after another.
    private var pasting: Task<Void, Never>?

    private let settings: AppSettings
    private let vocabulary: VocabularyController
    private let speech: SpeechEngine
    private let recorder = AudioRecorder()
    private let computerRecorder = SystemAudioRecorder()
    private var recordsComputerAudio = false
    private let inserter = TextInserter()
    private lazy var overlay = OverlayController(dictation: self)
    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "dictation")

    init(settings: AppSettings, vocabulary: VocabularyController, speech: SpeechEngine) {
        self.settings = settings
        self.vocabulary = vocabulary
        self.speech = speech
        recorder.onLevel = { [weak self] level in
            DispatchQueue.main.async {
                guard let self, self.flow.isRecording else { return }
                self.meter.push(level)
            }
        }
    }

    /// Nothing being recorded or transcribed.
    var isIdle: Bool { !flow.isRecording && !flow.isTranscribing }

    // MARK: - Input

    func press(at time: TimeInterval) { send(.press(readiness(), at: time)) }

    func release(at time: TimeInterval) { send(.release(at: time)) }

    /// Returns false if there was nothing to cancel.
    @discardableResult
    func cancel() -> Bool {
        guard flow.isRecording else { return false }
        send(.cancel)
        return true
    }

    /// The user typed or clicked, so our last paste no longer says what's before the cursor.
    func userTyped() { inserter.forgetLastInsertion() }

    func shutdown() {
        recorder.stop()
        computerRecorder.stop()
    }

    // MARK: - Flow

    private func send(_ event: DictationFlow<Clip, Output>.Event) {
        for effect in flow.handle(event) { perform(effect) }
        updateDisplay()
    }

    private func perform(_ effect: DictationFlow<Clip, Output>.Effect) {
        switch effect {
        case .startRecording: startRecording()
        case .stopRecording: finishRecording()
        case .discardRecording: _ = stopRecorders()
        case .waitForSecondTap(let tap):
            DispatchQueue.main.asyncAfter(deadline: .now() + DictationFlow<Clip, Output>.doubleTapWindow) {
                [weak self] in self?.send(.secondTapExpired(tap))
            }
        case .transcribe(let id, let clip): transcribe(id, clip)
        case .paste(let output): enqueuePaste { $0.paste(output) }
        case .beep: NSSound.beep()
        case .showError(let message): showError(message)
        }
    }

    private func updateDisplay() {
        let new: Display
        if flow.isRecording {
            new = .recording(handsFree: flow.recording == .handsFree)
        } else if let error {
            new = .error(error)
        } else if flow.isTranscribing {
            new = .transcribing
        } else {
            new = .idle
        }
        if case .error = new, errorTimeout == nil { hideErrorLater() }
        guard new != display else { return }
        let wasIdle = display == .idle
        display = new
        if new == .idle { overlay.hide() } else if wasIdle { overlay.show() }
    }

    /// Shows a message in the pill and the menu for a few seconds.
    func showError(_ message: String) {
        clearError()
        error = message
        updateDisplay()
    }

    /// Runs once the message is on screen: one that arrives while you're recording waits until you finish.
    private func hideErrorLater() {
        let work = DispatchWorkItem { [weak self] in
            self?.clearError()
            self?.updateDisplay()
        }
        errorTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func clearError() {
        error = nil
        errorTimeout?.cancel()
        errorTimeout = nil
    }

    // MARK: - Recording

    private func startRecording() {
        let start = Date()
        do {
            try recorder.start(deviceUID: settings.inputDeviceUID)
        } catch {
            send(.recordingFailed(error.localizedDescription))
            return
        }
        recordsComputerAudio = false
        if settings.includeComputerAudio {
            do {
                try computerRecorder.start()
                recordsComputerAudio = true
            } catch {
                logger.error("Computer audio unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
        clearError()  // don't let an old message cover this dictation
        logger.info("Recording started in \(Date().timeIntervalSince(start), format: .fixed(precision: 2))s")
        send(.recordingStarted)
        if settings.smartSpacing { FocusedTextReader.prepareFrontmostApp() }
        meter.reset()
        SoundEffect.start.play(if: settings.playSounds)
    }

    private func stopRecorders() -> RecordedAudio {
        let mic = recorder.stop()
        guard recordsComputerAudio else { return mic }
        recordsComputerAudio = false
        let computer = computerRecorder.stop()
        do {
            return try RecordedAudio.mixed(mic, computer)
        } catch {
            logger.error("Couldn't mix computer audio: \(error.localizedDescription, privacy: .public)")
            return mic
        }
    }

    private func finishRecording() {
        let audio = stopRecorders()
        let isProperNoun: ProperNounCheck = { ProperNouns.isProperNoun($0) }
        let style = settings.style(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        let clip = Clip(
            audio: audio,
            style: style,
            formatter: TextFormatter(
                removeFillers: settings.removeFillers,
                spokenPunctuation: settings.spokenPunctuation,
                automaticPunctuation: style.usesAutomaticPunctuation,
                numbersAsDigits: settings.numbersAsDigits,
                isProperNoun: isProperNoun
            ),
            replacer: style == .casual ? vocabulary.casualReplacer : vocabulary.standardReplacer,
            contextual: settings.smartSpacing
                ? ContextualFormatter(adjustsCapitalization: style.adjustsCapitalization, isProperNoun: isProperNoun)
                : nil
        )
        if audio.duration >= DictationFlow<Clip, Output>.minimumAudio {
            SoundEffect.finish.play(if: settings.playSounds)
        }
        send(.recorded(clip, duration: audio.duration))
    }

    // MARK: - Transcribing and pasting

    private func transcribe(_ id: Int, _ clip: Clip) {
        let previous = transcribing
        transcribing = Task { [weak self, speech] in
            await previous?.value
            do {
                let raw = try await speech.transcribe(clip.audio, boost: clip.style == .casual ? .casual : .standard)
                let formatted = clip.formatter.formatDetailed(clip.replacer.apply(raw))
                let text = clip.style.apply(formatted.text, keepFinalPunctuation: formatted.endsWithSpokenPunctuation)
                let output = Output(
                    text: text, endsWithSpokenPunctuation: formatted.endsWithSpokenPunctuation, clip: clip)
                self?.send(.transcribed(id, output))
            } catch {
                self?.logger.error("Transcription failed: \(error.localizedDescription, privacy: .public)")
                self?.send(.failed(id, message: "Transcription failed: \(error.localizedDescription)"))
            }
        }
    }

    /// Runs `paste` after earlier pastes have landed and it's safe to press ⌘V.
    private func enqueuePaste(_ paste: @escaping @MainActor (DictationController) -> Void) {
        let previous = pasting
        pasting = Task { [weak self] in
            await previous?.value
            while let self, self.isHoldingModifier() || !self.inserter.hasSettled {
                try? await Task.sleep(for: .milliseconds(20))
            }
            if let self { paste(self) }
        }
    }

    private func paste(_ output: Output) {
        var text = output.text
        var snapshot = FocusedTextReader.read()
        if let contextual = output.clip.contextual, !text.isEmpty {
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
            text = contextual.adapt(text, to: snapshot.context, keepFinalPeriod: output.endsWithSpokenPunctuation)
            logger.info("Insertion context from \(source, privacy: .public)")
        }

        let duration = output.clip.audio.duration
        let elapsed = Date().timeIntervalSince(output.clip.finishedAt)
        lastTiming = String(format: "%.1fs audio → %.2fs to text", duration, elapsed)
        logger.info(
            "Transcribed \(duration, format: .fixed(precision: 1))s in \(elapsed, format: .fixed(precision: 2))s")

        guard !text.isEmpty else { return }
        lastTranscript = text.trimmingCharacters(in: .whitespacesAndNewlines)
        inserter.insert(text, into: snapshot)
    }

    // MARK: - Menu actions

    /// A recording that couldn't be transcribed is still in memory.
    var canRetry: Bool { flow.canRetry }

    func retryLastDictation() { send(.retry) }

    func copyLastTranscript() {
        guard let lastTranscript else { return }
        inserter.copyToClipboard(lastTranscript)
    }

    func pasteLastTranscript() {
        guard let lastTranscript else { return }
        // Let the menu close and focus return to the previous app first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.enqueuePaste { $0.inserter.insert(lastTranscript) }
        }
    }
}

/// Recent microphone loudness for the pill. Separate because it changes many times a second.
@MainActor
final class LevelMeter: ObservableObject {
    @Published private(set) var levels = [Float](repeating: 0, count: 16)

    func push(_ level: Float) {
        levels = levels.dropFirst() + [level]
    }

    func reset() {
        levels = [Float](repeating: 0, count: levels.count)
    }
}
