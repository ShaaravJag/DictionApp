import Foundation

/// The rules of dictating: what each key press does, and when text gets pasted.
///
/// Feed it events and carry out the effects it returns, in order. It has no clock, audio or UI of
/// its own, so every rule can be tested.
///
/// - `Clip`: a finished recording, ready to transcribe.
/// - `Output`: a finished transcription, ready to paste.
public struct DictationFlow<Clip, Output> {
    public enum Recording: Equatable, Sendable {
        case off
        /// The microphone is being switched on.
        case starting
        /// Recording for as long as the key is held.
        case holding(since: TimeInterval)
        /// The key was only tapped: a second tap makes it hands-free, otherwise it's dropped.
        case awaitingSecondTap(Int)
        case handsFree
    }

    /// Whether a new recording could start right now.
    public enum Readiness: Equatable, Sendable {
        case ready
        /// Not now: the model is loading or a meeting is being recorded.
        case busy
        case unavailable(String)
    }

    public enum Event {
        /// Times are when the key itself moved: switching the microphone on can take a while,
        /// and mustn't make a hold look like a tap.
        case press(Readiness, at: TimeInterval)
        case release(at: TimeInterval)
        case recordingStarted
        case recordingFailed(String)
        case secondTapExpired(Int)
        /// Esc, or the key turned out to be part of a shortcut.
        case cancel
        /// The recording was stopped and is ready.
        case recorded(Clip, duration: TimeInterval)
        case transcribed(Int, Output)
        case failed(Int, message: String)
        /// Transcribe the last failed recording again.
        case retry
    }

    public enum Effect {
        case startRecording
        /// Stop and report back with `.recorded`.
        case stopRecording
        case discardRecording
        /// Report `.secondTapExpired` with this number after `doubleTapWindow`.
        case waitForSecondTap(Int)
        case transcribe(Int, Clip)
        case paste(Output)
        case beep
        case showError(String)
    }

    /// A press shorter than this is a tap.
    public static var tapThreshold: TimeInterval { 0.3 }
    /// How long to wait for the second tap.
    public static var doubleTapWindow: TimeInterval { 0.35 }
    /// Anything shorter has no speech in it.
    public static var minimumAudio: TimeInterval { 0.3 }

    private struct Job {
        let id: Int
        let clip: Clip
        /// Set when it's done but an earlier dictation isn't.
        var output: Output?
    }

    public private(set) var recording = Recording.off
    /// Dictations not pasted yet, in the order they were spoken.
    private var jobs: [Job] = []
    /// The last recording that couldn't be transcribed, kept so it can be retried.
    private var failedJob: Job?
    private var pressedAt: TimeInterval = 0
    private var lastTap = 0
    private var lastJob = 0

    public init() {}

    public var isRecording: Bool { recording != .off }
    public var isTranscribing: Bool { !jobs.isEmpty }
    public var canRetry: Bool { failedJob != nil }

    public mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .press(let readiness, let time):
            return press(readiness, at: time)

        case .recordingStarted:
            guard recording == .starting else { return [] }
            recording = .holding(since: pressedAt)
            return []

        case .recordingFailed(let message):
            guard recording == .starting else { return [] }
            recording = .off
            return [.showError(message)]

        case .release(let time):
            guard case .holding(let since) = recording else { return [] }
            if time - since < Self.tapThreshold {
                lastTap += 1
                recording = .awaitingSecondTap(lastTap)
                return [.waitForSecondTap(lastTap)]
            }
            recording = .off
            return [.stopRecording]

        case .secondTapExpired(let tap):
            guard recording == .awaitingSecondTap(tap) else { return [] }
            recording = .off
            return [.discardRecording]

        case .cancel:
            guard isRecording else { return [] }
            recording = .off
            return [.discardRecording]

        case .recorded(let clip, let duration):
            guard duration >= Self.minimumAudio else { return [] }
            lastJob += 1
            jobs.append(Job(id: lastJob, clip: clip))
            return [.transcribe(lastJob, clip)]

        case .transcribed(let id, let output):
            guard let index = jobs.firstIndex(where: { $0.id == id }) else { return [] }
            jobs[index].output = output
            return pasteFinished()

        case .failed(let id, let message):
            guard let index = jobs.firstIndex(where: { $0.id == id }) else { return [] }
            let job = jobs.remove(at: index)
            // A failed retry doesn't push out a newer recording that failed meanwhile.
            if job.id > failedJob?.id ?? 0 { failedJob = job }
            return [.showError(message)] + pasteFinished()

        case .retry:
            guard let job = failedJob else { return [] }
            failedJob = nil
            jobs.append(job)
            return [.transcribe(job.id, job.clip)]

        }
    }

    /// Pastes every finished dictation that has no unfinished one before it.
    private mutating func pasteFinished() -> [Effect] {
        var effects: [Effect] = []
        while let output = jobs.first?.output {
            effects.append(.paste(output))
            jobs.removeFirst()
        }
        return effects
    }

    private mutating func press(_ readiness: Readiness, at time: TimeInterval) -> [Effect] {
        switch recording {
        case .awaitingSecondTap:
            recording = .handsFree
            return []
        case .handsFree:
            recording = .off
            return [.stopRecording]
        case .starting, .holding:
            return []
        case .off:
            break
        }
        switch readiness {
        case .busy:
            return [.beep]
        case .unavailable(let message):
            return [.showError(message)]
        case .ready:
            recording = .starting
            pressedAt = time
            return [.startRecording]
        }
    }
}

extension DictationFlow.Effect: Equatable where Clip: Equatable, Output: Equatable {}
