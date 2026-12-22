import Testing

@testable import DictationCore

@Suite struct DictationFlowTests {
    typealias Flow = DictationFlow<String, String>
    typealias Effects = [Flow.Effect]

    /// Holds the key long enough to record `clip`, and returns what happens on release.
    func dictate(_ clip: String, _ flow: inout Flow, at time: Double = 0) -> Effects {
        #expect(flow.handle(.press(.ready, at: time)) == [.startRecording])
        #expect(flow.handle(.recordingStarted) == [])
        #expect(flow.handle(.release(at: time + 1)) == [.stopRecording])
        return flow.handle(.recorded(clip, duration: 1))
    }

    /// Taps the key once.
    func tap(_ flow: inout Flow) -> Effects {
        _ = flow.handle(.press(.ready, at: 0))
        _ = flow.handle(.recordingStarted)
        return flow.handle(.release(at: 0.1))
    }

    @Test func holdSpeakReleasePastes() {
        var flow = Flow()
        #expect(dictate("a", &flow) == [.transcribe(1, "a")])
        #expect(flow.isTranscribing && !flow.isRecording)
        #expect(flow.handle(.transcribed(1, "A")) == [.paste("A")])
        #expect(!flow.isTranscribing)
    }

    @Test func singleTapIsDropped() {
        var flow = Flow()
        #expect(tap(&flow) == [.waitForSecondTap(1)])
        #expect(flow.isRecording)
        #expect(flow.handle(.secondTapExpired(1)) == [.discardRecording])
        #expect(!flow.isRecording)
    }

    @Test func doubleTapIsHandsFreeUntilTheNextPress() {
        var flow = Flow()
        _ = tap(&flow)
        #expect(flow.handle(.press(.ready, at: 0)) == [])
        #expect(flow.recording == .handsFree)
        #expect(flow.handle(.release(at: 0.3)) == [])
        #expect(flow.handle(.secondTapExpired(1)) == [], "the first tap's timer must not end hands-free")
        #expect(flow.handle(.press(.ready, at: 0)) == [.stopRecording])
        #expect(flow.handle(.release(at: 9)) == [])
    }

    @Test func anOldTapTimerDoesNotCancelALaterTap() {
        var flow = Flow()
        _ = tap(&flow)
        _ = flow.handle(.cancel)
        #expect(tap(&flow) == [.waitForSecondTap(2)])
        #expect(flow.handle(.secondTapExpired(1)) == [])
        #expect(flow.isRecording)
    }

    @Test func cancelDropsTheRecording() {
        var flow = Flow()
        #expect(flow.handle(.cancel) == [])
        _ = flow.handle(.press(.ready, at: 0))
        _ = flow.handle(.recordingStarted)
        #expect(flow.handle(.cancel) == [.discardRecording])
        #expect(flow.handle(.release(at: 2)) == [])
    }

    @Test func aSlowMicrophoneDoesNotTurnAHoldIntoATap() {
        var flow = Flow()
        _ = flow.handle(.press(.ready, at: 0))
        _ = flow.handle(.recordingStarted)  // whenever that is
        #expect(flow.handle(.release(at: 0.6)) == [.stopRecording])
    }

    @Test func tooShortToHoldSpeechIsIgnored() {
        var flow = Flow()
        _ = flow.handle(.press(.ready, at: 0))
        _ = flow.handle(.recordingStarted)
        _ = flow.handle(.release(at: 0.4))
        #expect(flow.handle(.recorded("a", duration: 0.2)) == [])
        #expect(!flow.isTranscribing)
    }

    @Test func cannotStartWhileBusyOrUnavailable() {
        var flow = Flow()
        #expect(flow.handle(.press(.busy, at: 0)) == [.beep])
        #expect(flow.handle(.press(.unavailable("No microphone"), at: 0)) == [.showError("No microphone")])
        #expect(!flow.isRecording)
    }

    @Test func handsFreeCanStillBeFinishedWhileBusy() {
        var flow = Flow()
        _ = tap(&flow)
        _ = flow.handle(.press(.ready, at: 0))
        #expect(flow.handle(.press(.busy, at: 0)) == [.stopRecording])
    }

    @Test func microphoneFailureIsReported() {
        var flow = Flow()
        _ = flow.handle(.press(.ready, at: 0))
        #expect(flow.handle(.recordingFailed("No input")) == [.showError("No input")])
        #expect(!flow.isRecording)
    }

    @Test func aResultIsPastedOnlyOnce() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.transcribed(1, "A"))
        #expect(flow.handle(.transcribed(1, "A")) == [])
    }

    // MARK: Dictating while transcribing

    @Test func pressWhileTranscribingStartsANewRecording() {
        var flow = Flow()
        _ = dictate("a", &flow)
        #expect(flow.handle(.press(.ready, at: 0)) == [.startRecording])
        #expect(flow.isRecording && flow.isTranscribing)
    }

    @Test func overlappingDictationsPasteInSpokenOrder() {
        var flow = Flow()
        #expect(dictate("a", &flow) == [.transcribe(1, "a")])
        #expect(dictate("b", &flow, at: 2) == [.transcribe(2, "b")])
        #expect(dictate("c", &flow, at: 4) == [.transcribe(3, "c")])
        // Even if they finish out of order.
        #expect(flow.handle(.transcribed(2, "B")) == [])
        #expect(flow.handle(.transcribed(1, "A")) == [.paste("A"), .paste("B")])
        #expect(flow.handle(.transcribed(3, "C")) == [.paste("C")])
        #expect(!flow.isTranscribing)
    }

    @Test func aFailureDoesNotHoldUpLaterDictations() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = dictate("b", &flow, at: 2)
        #expect(flow.handle(.transcribed(2, "B")) == [])
        #expect(flow.handle(.failed(1, message: "Oops")) == [.showError("Oops"), .paste("B")])
    }

    @Test func cancelLeavesTheTranscriptionInProgressAlone() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.press(.ready, at: 0))
        #expect(flow.handle(.cancel) == [.discardRecording])
        #expect(flow.handle(.transcribed(1, "A")) == [.paste("A")])
    }

    // MARK: Retrying

    @Test func failedTranscriptionCanBeRetriedWithTheSameClip() {
        var flow = Flow()
        #expect(!flow.canRetry)
        _ = dictate("a", &flow)
        #expect(flow.handle(.failed(1, message: "Oops")) == [.showError("Oops")])
        #expect(flow.canRetry && !flow.isTranscribing)
        #expect(flow.handle(.retry) == [.transcribe(1, "a")])
        #expect(!flow.canRetry, "one retry at a time")
        #expect(flow.handle(.retry) == [])
        #expect(flow.handle(.transcribed(1, "A")) == [.paste("A")])
        #expect(!flow.canRetry, "dropped once it worked")
    }

    @Test func aRetryCanFailAndBeRetriedAgain() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.failed(1, message: "Oops"))
        _ = flow.handle(.retry)
        _ = flow.handle(.failed(1, message: "Again"))
        #expect(flow.handle(.retry) == [.transcribe(1, "a")])
    }

    @Test func onlyTheLatestFailureIsKept() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.failed(1, message: "Oops"))
        _ = dictate("b", &flow, at: 2)
        #expect(flow.canRetry, "a newer dictation in progress doesn't drop it")
        _ = flow.handle(.failed(2, message: "Oops"))
        #expect(flow.handle(.retry) == [.transcribe(2, "b")])
    }

    @Test func aFailedRetryDoesNotReplaceANewerFailure() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.failed(1, message: "Oops"))
        _ = dictate("b", &flow, at: 2)
        _ = flow.handle(.retry)  // queued behind "b"
        _ = flow.handle(.failed(2, message: "Oops"))
        _ = flow.handle(.failed(1, message: "Oops"))
        #expect(flow.handle(.retry) == [.transcribe(2, "b")])
    }

    @Test func aLaterSuccessKeepsTheFailedOne() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.failed(1, message: "Oops"))
        _ = dictate("b", &flow, at: 2)
        _ = flow.handle(.transcribed(2, "B"))
        #expect(flow.handle(.retry) == [.transcribe(1, "a")])
    }
}
