import DictationCore
import Foundation
import OSLog

/// Meeting Mode: records the mic (Me) and the computer's audio (Them) for as long as you like,
/// transcribes them in short pieces as it goes, and writes a timestamped Markdown transcript.
///
/// Only the piece currently being spoken is kept in memory; audio is never saved.
@MainActor
final class MeetingRecorder {
    let startedAt = Date()
    let fileURL: URL
    /// The "Include Computer Audio" setting when the meeting started.
    let wantsComputerAudio: Bool
    /// False if computer audio is off or couldn't be captured (the transcript is mic-only).
    private(set) var capturesComputerAudio = false
    private let deviceUID: String?

    private let transcriber: ParakeetTranscriber
    private let replacer: VocabularyReplacer
    private let formatter: TextFormatter
    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "meeting")

    private let mic = AudioRecorder()
    private let computer = SystemAudioRecorder()
    private var micSegmenter = SpeechSegmenter()
    private var computerSegmenter = SpeechSegmenter()
    private var pumpTimer: Timer?
    /// Segments are transcribed one after another, in the order they finished.
    private var queue: Task<Void, Never>?
    private var lines: [MeetingLine] = []

    init(
        transcriber: ParakeetTranscriber, replacer: VocabularyReplacer, formatter: TextFormatter, folder: URL,
        deviceUID: String?, includeComputerAudio: Bool
    ) {
        self.deviceUID = deviceUID
        wantsComputerAudio = includeComputerAudio
        self.transcriber = transcriber
        self.replacer = replacer
        self.formatter = formatter
        fileURL = Self.uniqueFile(in: folder, for: startedAt)
    }

    var elapsed: TimeInterval { Date().timeIntervalSince(startedAt) }

    /// True once any computer audio has come through (false for a while usually means the
    /// System Audio Recording permission is off).
    var hasHeardComputerAudio: Bool { computer.hasHeardAudio }

    func start() throws {
        // Header now, lines as they're transcribed: a crash loses only the last few seconds.
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let header = "# \(Self.title(for: startedAt))\n\n_Recording…_\n\n"
        try header.write(to: fileURL, atomically: true, encoding: .utf8)

        do {
            try mic.start(deviceUID: deviceUID)
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            throw error
        }
        if wantsComputerAudio {
            do {
                try computer.start()
                capturesComputerAudio = true
            } catch {
                logger.error("Computer audio unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }

        pumpTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pump() }
        }
    }

    /// Stops recording, finishes transcribing, and rewrites the file in its final, tidy form.
    /// Returns the final Markdown.
    func stop() async -> String {
        pumpTimer?.invalidate()
        pumpTimer = nil
        let duration = elapsed

        feed(mic.stop(), as: .me)
        enqueue(micSegmenter.flush(), as: .me)
        if capturesComputerAudio {
            feed(computer.stop(), as: .them)
            enqueue(computerSegmenter.flush(), as: .them)
        }
        await queue?.value

        let markdown = MeetingTranscript.markdown(
            title: Self.title(for: startedAt),
            duration: duration,
            lines: MeetingTranscript.clean(lines)
        )
        do {
            try markdown.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            logger.error("Couldn't save meeting transcript: \(error.localizedDescription, privacy: .public)")
        }
        logger.info("Meeting saved: \(self.lines.count) segments, \(duration, format: .fixed(precision: 0))s")
        return markdown
    }

    // MARK: - Pipeline

    private func pump() {
        feed(mic.drain(), as: .me)
        if capturesComputerAudio { feed(computer.drain(), as: .them) }
    }

    private func feed(_ audio: RecordedAudio, as speaker: MeetingSpeaker) {
        let segments = speaker == .me ? micSegmenter.append(audio) : computerSegmenter.append(audio)
        enqueue(segments, as: speaker)
    }

    private func enqueue(_ segments: [SpeechSegment], as speaker: MeetingSpeaker) {
        for segment in segments {
            let previous = queue
            let transcriber = self.transcriber, replacer = self.replacer, formatter = self.formatter
            queue = Task { [weak self] in
                await previous?.value
                do {
                    let raw = try await transcriber.transcribe(segment.audio, boost: .standard)
                    let text = formatter.format(replacer.apply(raw))
                    guard !text.isEmpty else { return }
                    self?.add(MeetingLine(start: segment.start, end: segment.end, speaker: speaker, text: text))
                } catch {
                    self?.logger.error("Meeting segment failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func add(_ line: MeetingLine) {
        lines.append(line)
        guard let handle = try? FileHandle(forWritingTo: fileURL) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data((line.markdown + "\n\n").utf8))
    }

    // MARK: - Naming

    static func title(for date: Date) -> String {
        "Meeting — " + date.formatted(date: .abbreviated, time: .shortened)
    }

    /// `2026-12-07 14-30.md`, or `2026-12-07 14-30 (2).md` if that exists.
    static func uniqueFile(in folder: URL, for date: Date) -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH-mm"
        let base = formatter.string(from: date)
        var url = folder.appendingPathComponent("\(base).md")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) (\(n)).md")
            n += 1
        }
        return url
    }
}
