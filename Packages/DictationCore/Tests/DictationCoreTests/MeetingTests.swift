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
        #expect(
            cleaned.map(\.text) == [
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

    @Test func keepsMyWordsWhenTheyOnlySharedCommonOnes() {
        let them = line(
            0, 30, .them,
            "So the thing I wanted to say is that the budget is fine, and we think the team can ship it by June, "
                + "but I should check with them on Friday.")
        for text in ["Yeah, I think so.", "I think we should wait for the team.", "Is that the budget for June?"] {
            #expect(!MeetingTranscript.isBleed(line(10, 12, .me, text), in: [them]), "\(text)")
        }
    }

    @Test func dropsEchoSplitAcrossTheirSegments() {
        let them = [line(0, 3, .them, "We should ship the"), line(3, 6, .them, "new build on Friday.")]
        #expect(MeetingTranscript.isBleed(line(1, 5, .me, "ship the new build on Friday"), in: them.reversed()))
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

@Suite struct AudioMixingTests {
    @Test func padsShorterAndAdds() throws {
        let a = RecordedAudio(samples: [0.1, 0.2, 0.3], sampleRate: 16_000)
        let b = RecordedAudio(samples: [0.5], sampleRate: 16_000)
        let mixed = try RecordedAudio.mixed(a, b)
        #expect(mixed.sampleRate == 16_000)
        #expect(mixed.samples.count == 3)
        #expect(abs(mixed.samples[0] - 0.6) < 0.0001)
        #expect(abs(mixed.samples[2] - 0.3) < 0.0001)
    }

    @Test func clamps() throws {
        let loud = RecordedAudio(samples: [0.8, -0.8], sampleRate: 16_000)
        #expect(try RecordedAudio.mixed(loud, loud).samples == [1, -1])
    }

    @Test func resamplesDifferentRates() throws {
        let mic = RecordedAudio(samples: [Float](repeating: 0.1, count: 48_000), sampleRate: 48_000)
        let computer = RecordedAudio(samples: [Float](repeating: 0.1, count: 22_050), sampleRate: 44_100)
        let mixed = try RecordedAudio.mixed(mic, computer)
        // 1 s and 0.5 s -> about 1 s at 16 kHz.
        #expect(abs(mixed.duration - 1) < 0.02)
    }

    @Test func emptySideIsIgnored() throws {
        let mic = RecordedAudio(samples: [0.2, 0.2], sampleRate: 16_000)
        let none = RecordedAudio(samples: [], sampleRate: 48_000)
        #expect(try RecordedAudio.mixed(mic, none).samples == [0.2, 0.2])
    }
}

@Suite struct AudioDevicesTests {
    /// Every listed mic can be looked up again by its saved ID (needs at least one mic).
    @Test func listsMicrophonesAndFindsThemByUID() {
        let inputs = AudioDevices.inputs()
        print("Microphones: \(inputs.map(\.name))")
        #expect(!inputs.isEmpty)
        for device in inputs { #expect(AudioDevices.deviceID(forUID: device.uid) != nil) }
        #expect(AudioDevices.deviceID(forUID: "not-a-real-device") == nil)
    }
}
