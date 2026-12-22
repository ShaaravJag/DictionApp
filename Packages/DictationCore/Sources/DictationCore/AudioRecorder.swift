import AVFoundation
import Foundation

/// Captured microphone audio: mono float samples at the device's native rate.
public struct RecordedAudio: Sendable {
    public let samples: [Float]
    public let sampleRate: Double

    public init(samples: [Float], sampleRate: Double) {
        self.samples = samples
        self.sampleRate = sampleRate
    }

    public var duration: TimeInterval {
        sampleRate > 0 ? Double(samples.count) / sampleRate : 0
    }
}

public enum RecorderError: LocalizedError {
    case noInputDevice

    public var errorDescription: String? {
        switch self {
        case .noInputDevice: return "No microphone input is available."
        }
    }
}

/// Records a microphone into memory while dictation or a meeting is active.
///
/// A fresh `AVAudioEngine` is created for every recording so that switching
/// microphones (e.g. AirPods connecting) between dictations just works.
/// If one connects or disconnects during a recording, it carries on with a new engine.
///
/// Call it from the main thread.
public final class AudioRecorder: @unchecked Sendable {
    /// Nil while recording means the microphone was lost and we're trying to get one back.
    private var engine: AVAudioEngine?
    private var engineObserver: NSObjectProtocol?
    private var deviceUID: String?
    private let captured = CaptureBuffer()

    /// Called on the audio thread with a 0...1 loudness value for the UI meter.
    public var onLevel: (@Sendable (Float) -> Void)?

    public init() {}

    public private(set) var isRecording = false

    /// The microphone actually used by the last `start()` (nil if unknown).
    public private(set) var usedDeviceName: String?

    /// - Parameter deviceUID: a microphone from `AudioDevices.inputs()`. If it's nil or not
    ///   connected, the Mac's default microphone is used.
    public func start(deviceUID: String? = nil) throws {
        guard !isRecording else { return }
        self.deviceUID = deviceUID
        try startEngine { [captured] in captured.start(sampleRate: $0, at: nil) }
        isRecording = true
    }

    /// - Parameter prepare: gets the microphone's sample rate just before audio starts arriving.
    private func startEngine(prepare: (Double) -> Void) throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        #if os(macOS)
            usedDeviceName = AudioDevices.defaultInputName()
            if let deviceUID, var device = AudioDevices.deviceID(forUID: deviceUID), let unit = input.audioUnit {
                let status = AudioUnitSetProperty(
                    unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                    &device, UInt32(MemoryLayout<AudioDeviceID>.size)
                )
                if status == noErr { usedDeviceName = AudioDevices.name(of: device) }
            }
        #endif
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw RecorderError.noInputDevice
        }
        prepare(format.sampleRate)

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.append(buffer)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
        // Wait for the notification to finish: letting go of the engine inside it can deadlock.
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.restartIfStopped() }
        }
    }

    /// The engine stops itself when the audio devices change.
    private func restartIfStopped() {
        guard isRecording, let engine, !engine.isRunning else { return }
        stopEngine()
        restart()
    }

    private func restart() {
        guard isRecording, engine == nil else { return }
        do {
            try startEngine { [captured] in captured.resume(sampleRate: $0) }
            log.info("Microphone changed while recording")
        } catch {
            log.error("Microphone lost, trying again: \(error.localizedDescription, privacy: .public)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.restart() }
        }
    }

    private func stopEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    /// Stops recording and returns everything captured since `start()` or the last `drain()`.
    @discardableResult
    public func stop() -> RecordedAudio {
        isRecording = false
        stopEngine()
        return captured.drain()
    }

    /// Returns everything captured since the last `drain()` (or `start()`) and clears it,
    /// while recording continues. Used by Meeting Mode so long recordings stay small in memory.
    public func drain() -> RecordedAudio { captured.drain() }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        guard frames > 0 else { return }

        var mono = [Float](repeating: 0, count: frames)
        for c in 0..<channels {
            let ptr = channelData[c]
            for i in 0..<frames { mono[i] += ptr[i] }
        }
        if channels > 1 {
            let scale = 1 / Float(channels)
            for i in 0..<frames { mono[i] *= scale }
        }

        var sumSquares: Float = 0
        for v in mono { sumSquares += v * v }
        let rms = (sumSquares / Float(frames)).squareRoot()

        captured.append(mono, at: ProcessInfo.processInfo.systemUptime)
        // Map RMS (speech is roughly 0.01...0.3) onto a 0...1 meter.
        onLevel?(min(1, rms * 6))
    }
}
