import CoreAudio
import Testing

@testable import DictationCore

@Suite struct SystemAudioRecorderTests {
    /// Hands `buffers` over the way Core Audio does, and returns what's taken as the tap's audio.
    func tapAudio(_ buffers: [[Float]], interleaved: Bool, channels: Int) -> [Float] {
        let list = AudioBufferList.allocate(maximumBuffers: buffers.count)
        defer {
            for buffer in list { buffer.mData?.deallocate() }
            free(list.unsafeMutablePointer)
        }
        for (i, samples) in buffers.enumerated() {
            let data = UnsafeMutablePointer<Float>.allocate(capacity: samples.count)
            data.initialize(from: samples, count: samples.count)
            list[i] = AudioBuffer(
                mNumberChannels: interleaved ? UInt32(channels) : 1,
                mDataByteSize: UInt32(samples.count * MemoryLayout<Float>.size), mData: data)
        }
        return SystemAudioRecorder.tapAudio(in: list.unsafePointer, interleaved: interleaved, channels: channels)
    }

    let headsetMic: [Float] = [0.9, 0.9]

    @Test(arguments: [true, false])
    func aHeadsetsMicrophoneIsNotComputerAudio(interleaved: Bool) {
        #expect(tapAudio([headsetMic, [0.25, 0.5]], interleaved: interleaved, channels: 1) == [0.25, 0.5])
    }

    @Test func stereoIsAveraged() {
        #expect(tapAudio([[0, 0.5, 1, 0]], interleaved: true, channels: 2) == [0.25, 0.5])
        #expect(tapAudio([headsetMic, [0, 1], [0.5, 0]], interleaved: false, channels: 2) == [0.25, 0.5])
    }

    @Test func ourOwnCaptureDeviceIsNotOfferedAsAMicrophone() {
        #expect(AudioDevices.isOwn(AudioDevices.newOwnUID()))
        #expect(!AudioDevices.isOwn("BuiltInMicrophoneDevice"))
    }
}
