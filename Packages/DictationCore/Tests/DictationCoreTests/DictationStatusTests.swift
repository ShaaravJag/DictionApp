import Testing

@testable import DictationCore

@Suite struct DictationStatusTests {
    @Test func anErrorDuringARecordingWaitsUntilItCanBeSeen() {
        var status = DictationStatus()
        status.showError("Oops")
        #expect(status.update(isRecording: true, handsFree: false, isTranscribing: false) == nil)
        #expect(status.display == .recording(handsFree: false))

        #expect(status.update(isRecording: false, handsFree: false, isTranscribing: true) == 1)
        #expect(status.display == .error("Oops"))
    }

    @Test func anErrorGoesAwayAfterItsTime() {
        var status = DictationStatus()
        status.showError("Oops")
        #expect(status.update(isRecording: false, handsFree: false, isTranscribing: false) == 1)
        #expect(status.update(isRecording: false, handsFree: false, isTranscribing: false) == nil, "one countdown")
        status.errorExpired(1)
        #expect(status.update(isRecording: false, handsFree: false, isTranscribing: false) == nil)
        #expect(status.display == .idle)
    }

    @Test func anOldCountdownDoesNotHideANewerError() {
        var status = DictationStatus()
        status.showError("First")
        _ = status.update(isRecording: false, handsFree: false, isTranscribing: false)
        status.showError("Second")
        #expect(status.update(isRecording: false, handsFree: false, isTranscribing: false) == 2)
        status.errorExpired(1)
        _ = status.update(isRecording: false, handsFree: false, isTranscribing: false)
        #expect(status.display == .error("Second"))
    }

    @Test func recordingIsShownBeforeTranscribing() {
        var status = DictationStatus()
        _ = status.update(isRecording: true, handsFree: true, isTranscribing: true)
        #expect(status.display == .recording(handsFree: true))
        _ = status.update(isRecording: false, handsFree: false, isTranscribing: true)
        #expect(status.display == .transcribing)
    }
}
