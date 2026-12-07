import Foundation
import Testing
@testable import DictationCore

@Suite struct SpeechSegmenterTests {
    let rate = 16_000.0

    func tone(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * rate)).map { Float(sin(Double($0) * 0.1) * 0.1) }
    }

    func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * rate))
    }

    func audio(_ parts: [[Float]]) -> RecordedAudio {
        RecordedAudio(samples: parts.flatMap { $0 }, sampleRate: rate)
    }

    @Test func silenceProducesNothing() {
        var s = SpeechSegmenter()
        #expect(s.append(audio([silence(10)])).isEmpty)
        #expect(s.flush().isEmpty)
    }

    @Test func splitsAtPauses() {
        var s = SpeechSegmenter()
        let out = s.append(audio([silence(2), tone(2), silence(1), tone(3), silence(1)]))
        #expect(out.count == 2)
        // First starts just before the sound (with a little lead-in), at about 2 s.
        #expect(abs(out[0].start - 1.7) < 0.05)
        #expect(abs(out[1].start - 5) < 0.7)
        #expect(s.flush().isEmpty)
    }

    @Test func shortUtteranceWaitsForLongerPause() {
        var s = SpeechSegmenter()
        // 0.5 s "Yeah." then 0.8 s quiet: shorter than minLength, so not cut yet…
        #expect(s.append(audio([tone(0.5), silence(0.8)])).isEmpty)
        // …but a long pause cuts it.
        #expect(s.append(audio([silence(1)])).count == 1)
    }

    @Test func dropsClicks() {
        var s = SpeechSegmenter()
        #expect(s.append(audio([tone(0.1), silence(3)])).isEmpty)
    }

    @Test func capsLength() {
        var s = SpeechSegmenter()
        let out = s.append(audio([tone(70)]))
        #expect(out.count == 2)
        #expect(out.allSatisfy { $0.audio.duration <= 30.05 })
        #expect(s.flush().count == 1)
    }

    @Test func forcedCutPrefersRecentPause() {
        var s = SpeechSegmenter()
        // 25 s talk, 0.3 s breath, 10 s talk: the cut should land at the breath, not at 30 s.
        let out = s.append(audio([tone(25), silence(0.3), tone(10)]))
        #expect(out.count == 1)
        #expect(abs(out[0].audio.duration - 25.2) < 0.15)
        let rest = s.flush()
        #expect(rest.count == 1)
        #expect(abs(rest[0].start - 25.2) < 0.15)
    }

    @Test func worksAcrossManySmallChunks() {
        var s = SpeechSegmenter()
        let all = audio([tone(2), silence(1), tone(2), silence(1)]).samples
        var out: [SpeechSegment] = []
        var i = 0
        while i < all.count {
            let end = min(all.count, i + 1024)
            out += s.append(RecordedAudio(samples: Array(all[i..<end]), sampleRate: rate))
            i = end
        }
        #expect(out.count == 2)
    }
}

@Suite struct MeetingTranscriptTests {
    func line(_ start: Double, _ end: Double, _ speaker: MeetingSpeaker, _ text: String) -> MeetingLine {
        MeetingLine(start: start, end: end, speaker: speaker, text: text)
    }

    @Test func timestamps() {
        #expect(MeetingTranscript.timestamp(0) == "00:00:00")
        #expect(MeetingTranscript.timestamp(83.9) == "00:01:23")
        #expect(MeetingTranscript.timestamp(3725) == "01:02:05")
    }

    @Test func sortsAndMerges() {
        let lines = [
            line(10, 12, .them, "Sounds good."),
            line(0, 3, .me, "Hey, thanks for jumping on."),
            line(3.5, 6, .me, "Can you hear me?"),
            line(6.5, 9, .them, "Yeah, loud and clear."),
        ]
        let cleaned = MeetingTranscript.clean(lines)
        #expect(cleaned.map(\.text) == [
            "Hey, thanks for jumping on. Can you hear me?",
            "Yeah, loud and clear. Sounds good.",
        ])
        #expect(cleaned[0].end == 6)
    }

    @Test func doesNotMergeAcrossLongGaps() {
        let cleaned = MeetingTranscript.clean([line(0, 2, .me, "One."), line(10, 12, .me, "Two.")])
        #expect(cleaned.count == 2)
    }

    @Test func dropsSpeakerBleed() {
        let them = line(0, 6, .them, "We should ship the new build on Friday morning.")
        let echo = line(0.4, 6.2, .me, "should ship the new build Friday")
        let real = line(7, 9, .me, "Friday works for me, let's do it.")
        let cleaned = MeetingTranscript.clean([them, echo, real])
        #expect(cleaned.map(\.speaker) == [.them, .me])
        #expect(cleaned[1].text == real.text)
    }

    @Test func keepsShortInterjections() {
        let them = line(0, 6, .them, "Okay, yeah, so the plan is fine.")
        let me = line(2, 3, .me, "Yeah.")
        #expect(!MeetingTranscript.isBleed(me, in: [them]))
    }

    @Test func rendersMarkdown() {
        let md = MeetingTranscript.markdown(
            title: "Meeting",
            duration: 65,
            lines: [line(4, 5, .me, "Hi."), line(7, 8, .them, "Hello.")]
        )
        #expect(md == "# Meeting\n\nDuration: 00:01:05\n\n[00:00:04] **Me:** Hi.\n\n[00:00:07] **Them:** Hello.\n")
    }
}
