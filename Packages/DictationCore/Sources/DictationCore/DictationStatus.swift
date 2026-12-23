import Foundation

/// What the pill and the menu show about dictation, and for how long an error stays.
public struct DictationStatus: Sendable {
    public enum Display: Equatable, Sendable {
        case idle
        case recording(handsFree: Bool)
        case transcribing
        case error(String)
    }

    /// How long an error is shown.
    public static let errorDuration: TimeInterval = 3

    public private(set) var display = Display.idle
    private var error: String?
    private var isCountingDown = false
    private var lastCountdown = 0

    public init() {}

    /// The error appears at the next `update`, or once you finish recording.
    public mutating func showError(_ message: String) {
        clearError()
        error = message
    }

    public mutating func clearError() {
        error = nil
        isCountingDown = false
    }

    /// Works out what to show. If it returns a number, call `errorExpired` with it after `errorDuration`.
    public mutating func update(isRecording: Bool, handsFree: Bool, isTranscribing: Bool) -> Int? {
        if isRecording {
            display = .recording(handsFree: handsFree)
        } else if let error {
            display = .error(error)
        } else {
            display = isTranscribing ? .transcribing : .idle
        }
        // Counting starts once the error is on screen, not while a recording covers it.
        guard case .error = display, !isCountingDown else { return nil }
        isCountingDown = true
        lastCountdown += 1
        return lastCountdown
    }

    public mutating func errorExpired(_ countdown: Int) {
        guard isCountingDown, countdown == lastCountdown else { return }
        clearError()
    }
}
