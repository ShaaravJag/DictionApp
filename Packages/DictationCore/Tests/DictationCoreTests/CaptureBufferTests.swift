import Testing

@testable import DictationCore

@Suite struct CaptureBufferTests {
    func tone(_ seconds: Double, rate: Double = 16_000) -> [Float] {
        [Float](repeating: 0.5, count: Int(seconds * rate))
    }

    @Test func handsOverWhatArrivedSinceLastTime() {
        let buffer = CaptureBuffer()
        buffer.start(sampleRate: 16_000, at: nil)
        buffer.append([1, 2], at: 10)
        buffer.append([3], at: 10)
        #expect(buffer.drain().samples == [1, 2, 3])
        #expect(buffer.drain().samples.isEmpty)
        buffer.append([4], at: 10)
        #expect(buffer.drain().samples == [4])
    }

    @Test func aLostMicrophoneLeavesSilenceSoLaterWordsKeepTheirTime() {
        let buffer = CaptureBuffer()
        buffer.start(sampleRate: 16_000, at: nil)
        buffer.append(tone(1), at: 101)
        #expect(abs(buffer.drain().duration - 1) < 0.001)  // Meeting Mode drains twice a second
        buffer.resume(sampleRate: 16_000)
        buffer.append(tone(1), at: 105)  // 3 s missing
        let audio = buffer.drain()
        #expect(abs(audio.duration - 4) < 0.001)
        #expect(audio.samples.first == 0 && audio.samples.last == 0.5)
    }

    @Test func aDeviceWithAnotherRateContinuesTheSameRecording() {
        let buffer = CaptureBuffer()
        buffer.start(sampleRate: 48_000, at: nil)
        buffer.append(tone(1, rate: 48_000), at: 1)
        buffer.resume(sampleRate: 24_000)  // AirPods
        buffer.append(tone(1, rate: 24_000), at: 2)
        let audio = buffer.drain()
        #expect(audio.sampleRate == 16_000)
        #expect(abs(audio.duration - 2) < 0.05)
        buffer.append(tone(1, rate: 24_000), at: 3)
        #expect(buffer.drain().sampleRate == 24_000)
    }

    @Test func audioThatStartsLateKeepsItsPlace() {
        let buffer = CaptureBuffer()
        buffer.start(sampleRate: 16_000, at: 100)
        buffer.append(tone(1), at: 111)  // nothing played for 10 s
        #expect(abs(buffer.drain().duration - 11) < 0.001)
    }

    @Test func unevenDeliveryAddsNothing() {
        let buffer = CaptureBuffer()
        buffer.start(sampleRate: 16_000, at: nil)
        for time in [1.0, 1.15, 1.45, 1.46, 1.47, 1.6] { buffer.append(tone(0.1), at: time) }
        #expect(abs(buffer.drain().duration - 0.6) < 0.001)
    }

    @Test func aNewRecordingStartsClean() {
        let buffer = CaptureBuffer()
        buffer.start(sampleRate: 48_000, at: nil)
        buffer.append(tone(1, rate: 48_000), at: 1)
        buffer.resume(sampleRate: 16_000)
        buffer.append(tone(1), at: 2)
        buffer.start(sampleRate: 16_000, at: nil)
        buffer.append(tone(1), at: 50)
        #expect(abs(buffer.drain().duration - 1) < 0.001)
    }
}
