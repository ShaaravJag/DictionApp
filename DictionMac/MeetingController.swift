import AppKit
import DictationCore

/// Starts and stops meeting transcripts, and tracks what the menu shows about them.
@MainActor
final class MeetingController: ObservableObject {
    /// The meeting being recorded, if any. Push-to-talk is paused while it runs.
    @Published private(set) var current: MeetingRecorder?
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var isSaving = false
    /// Recording for a while but no computer audio yet: usually the permission is off.
    @Published private(set) var isMissingComputerAudio = false
    @Published private(set) var lastTranscript: String?
    private var lastURL: URL?
    private var clock: Timer?
    private var saving: Task<Void, Never>?

    private let settings: AppSettings
    private let vocabulary: VocabularyController

    /// Recording, or still writing the transcript.
    var isActive: Bool { current != nil || isSaving }

    static let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DictionApp Meetings", isDirectory: true)

    init(settings: AppSettings, vocabulary: VocabularyController) {
        self.settings = settings
        self.vocabulary = vocabulary
    }

    func start(transcriber: ParakeetTranscriber) throws {
        guard !isActive else { return }
        let formatter = TextFormatter(
            removeFillers: settings.removeFillers,
            spokenPunctuation: false,  // people in meetings don't say "comma"
            automaticPunctuation: true,
            numbersAsDigits: settings.numbersAsDigits,
            isProperNoun: { ProperNouns.isProperNoun($0) }
        )
        let recorder = MeetingRecorder(
            transcriber: transcriber, replacer: vocabulary.standardReplacer, formatter: formatter,
            folder: Self.folder, deviceUID: settings.inputDeviceUID,
            includeComputerAudio: settings.includeComputerAudio
        )
        try recorder.start()
        current = recorder
        elapsed = 0
        isMissingComputerAudio = recorder.wantsComputerAudio && !recorder.capturesComputerAudio
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard let current else { return }
        elapsed = current.elapsed
        isMissingComputerAudio =
            current.wantsComputerAudio
            && (!current.capturesComputerAudio || (current.elapsed > 20 && !current.hasHeardComputerAudio))
    }

    /// Stops recording and saves the transcript. If it's already being saved, waits for that.
    func stop() async {
        guard let recorder = current else {
            await saving?.value
            return
        }
        clock?.invalidate()
        clock = nil
        current = nil
        isSaving = true
        let save = Task {
            lastTranscript = await recorder.stop()
            lastURL = recorder.fileURL
            isSaving = false
            isMissingComputerAudio = false
        }
        saving = save
        await save.value
    }

    func copyLastTranscript() {
        guard let lastTranscript else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lastTranscript, forType: .string)
    }

    func openFolder() {
        if let lastURL, FileManager.default.fileExists(atPath: lastURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([lastURL])
        } else {
            try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(Self.folder)
        }
    }

    /// "4:05", or "1:04:05" for an hour or more.
    var clockText: String {
        let total = Int(elapsed)
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }
}
