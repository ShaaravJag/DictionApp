import Testing

@testable import DictationCore

@Suite struct DictationFlowTests {
    typealias Flow = DictationFlow<String, String>
    typealias Effects = [Flow.Effect]

    /// Holds the key long enough to record `clip`, and returns what happens on release.
    func dictate(_ clip: String, _ flow: inout Flow, at time: Double = 0) -> Effects {
        #expect(flow.handle(.press(.ready)) == [.startRecording])
        #expect(flow.handle(.recordingStarted(at: time)) == [])
        #expect(flow.handle(.release(at: time + 1)) == [.stopRecording])
        return flow.handle(.recorded(clip, duration: 1))
    }

    /// Taps the key once.
    func tap(_ flow: inout Flow) -> Effects {
        _ = flow.handle(.press(.ready))
        _ = flow.handle(.recordingStarted(at: 0))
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
        #expect(flow.handle(.press(.ready)) == [])
        #expect(flow.recording == .handsFree)
        #expect(flow.handle(.release(at: 0.3)) == [])
        #expect(flow.handle(.secondTapExpired(1)) == [], "the first tap's timer must not end hands-free")
        #expect(flow.handle(.press(.ready)) == [.stopRecording])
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
        _ = flow.handle(.press(.ready))
        _ = flow.handle(.recordingStarted(at: 0))
        #expect(flow.handle(.cancel) == [.discardRecording])
        #expect(flow.handle(.release(at: 2)) == [])
    }

    @Test func tooShortToHoldSpeechIsIgnored() {
        var flow = Flow()
        _ = flow.handle(.press(.ready))
        _ = flow.handle(.recordingStarted(at: 0))
        _ = flow.handle(.release(at: 0.4))
        #expect(flow.handle(.recorded("a", duration: 0.2)) == [])
        #expect(!flow.isTranscribing)
    }

    @Test func cannotStartWhileBusyOrUnavailable() {
        var flow = Flow()
        #expect(flow.handle(.press(.busy)) == [.beep])
        #expect(flow.handle(.press(.unavailable("No microphone"))) == [.showError("No microphone")])
        #expect(!flow.isRecording)
    }

    @Test func handsFreeCanStillBeFinishedWhileBusy() {
        var flow = Flow()
        _ = tap(&flow)
        _ = flow.handle(.press(.ready))
        #expect(flow.handle(.press(.busy)) == [.stopRecording])
    }

    @Test func microphoneFailureIsReported() {
        var flow = Flow()
        _ = flow.handle(.press(.ready))
        #expect(flow.handle(.recordingFailed("No input")) == [.showError("No input")])
        #expect(!flow.isRecording)
    }

    @Test func failedTranscriptionIsReported() {
        var flow = Flow()
        _ = dictate("a", &flow)
        #expect(flow.handle(.failed(1, message: "Oops")) == [.showError("Oops")])
        #expect(!flow.isTranscribing)
    }

    @Test func aResultIsPastedOnlyOnce() {
        var flow = Flow()
        _ = dictate("a", &flow)
        _ = flow.handle(.transcribed(1, "A"))
        #expect(flow.handle(.transcribed(1, "A")) == [])
    }

    @Test func pressWhileTranscribingIsIgnored() {
        var flow = Flow()
        _ = dictate("a", &flow)
        #expect(flow.handle(.press(.ready)) == [])
        #expect(!flow.isRecording)
    }
}
