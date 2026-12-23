#if os(macOS)
    import AudioToolbox
    import CoreAudio
    import Foundation

    public enum SystemAudioError: LocalizedError {
        case coreAudio(String, OSStatus)
        case unsupportedFormat

        public var errorDescription: String? {
            switch self {
            case .coreAudio(let step, let status): return "Couldn't capture computer audio (\(step), error \(status))."
            case .unsupportedFormat: return "Couldn't capture computer audio (unexpected audio format)."
            }
        }
    }

    /// Records everything the Mac plays (other people on a call) using a Core Audio process tap.
    ///
    /// Same shape as `AudioRecorder`: `start()`, `drain()`, `stop()`. Audio is mono float at the
    /// output device's rate. The first start asks for "System Audio Recording" permission; if it's
    /// denied, macOS delivers silence rather than an error, so callers watch `hasHeardAudio`.
    /// If the output device changes during a recording, it carries on with the new one.
    ///
    /// Call it from the main thread.
    public final class SystemAudioRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var heardAudio = false
        private let captured = CaptureBuffer()

        private var tapID = AudioObjectID(kAudioObjectUnknown)
        private var aggregateID = AudioObjectID(kAudioObjectUnknown)
        private var procID: AudioDeviceIOProcID?
        /// The output device being used as the clock.
        private var outputUID: String?
        private var isWatchingOutput = false
        private let queue = DispatchQueue(label: "com.dictionapp.system-audio", qos: .userInitiated)

        /// Called on the audio thread with a 0...1 loudness value.
        public var onLevel: (@Sendable (Float) -> Void)?

        public init() {}

        public private(set) var isRecording = false

        /// True once any non-silent sample has arrived (false usually means permission is off).
        public var hasHeardAudio: Bool { lock.withLock { heardAudio } }

        public func start() throws {
            guard !isRecording else { return }
            lock.withLock { heardAudio = false }
            // Audio may only arrive once something plays, so count from now.
            let now = ProcessInfo.processInfo.systemUptime
            try startCapture { [captured] in captured.start(sampleRate: $0, at: now) }
            isRecording = true
            watchOutputDevice()
        }

        /// - Parameter prepare: gets the sample rate just before audio starts arriving.
        private func startCapture(prepare: (Double) -> Void) throws {
            do {
                // 1. A private mono tap of all system audio, except our own sounds.
                let excluded = Self.ownProcessObject().map { [$0] } ?? []
                let description = CATapDescription(monoGlobalTapButExcludeProcesses: excluded)
                description.uuid = UUID()
                description.muteBehavior = .unmuted
                description.isPrivate = true
                description.name = "DictionApp Meeting Tap"
                try check("create tap", AudioHardwareCreateProcessTap(description, &tapID))

                // 2. A private aggregate device that contains the tap, clocked by the output device.
                let outputUID = try Self.defaultOutputDeviceUID()
                self.outputUID = outputUID
                let aggregate: [String: Any] = [
                    kAudioAggregateDeviceNameKey: "DictionApp Meeting Capture",
                    kAudioAggregateDeviceUIDKey: AudioDevices.newOwnUID(),
                    kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                    kAudioAggregateDeviceIsPrivateKey: true,
                    kAudioAggregateDeviceIsStackedKey: false,
                    kAudioAggregateDeviceTapAutoStartKey: true,
                    kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
                    kAudioAggregateDeviceTapListKey: [
                        [
                            kAudioSubTapDriftCompensationKey: true,
                            kAudioSubTapUIDKey: description.uuid.uuidString,
                        ]
                    ],
                ]
                try check("create device", AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID))

                // 3. Read the tap's format, then start pulling buffers.
                let format = try Self.tapFormat(tapID)
                guard format.mFormatID == kAudioFormatLinearPCM,
                    format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
                    format.mBitsPerChannel == 32
                else { throw SystemAudioError.unsupportedFormat }
                prepare(format.mSampleRate)
                let interleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
                let channelsPerFrame = Int(max(1, format.mChannelsPerFrame))

                var proc: AudioDeviceIOProcID?
                try check(
                    "start reading",
                    AudioDeviceCreateIOProcIDWithBlock(&proc, aggregateID, queue) {
                        [weak self] _, input, _, _, _ in
                        self?.append(input, interleaved: interleaved, channels: channelsPerFrame)
                    })
                procID = proc
                try check("start device", AudioDeviceStart(aggregateID, proc))
            } catch {
                stopCapture()
                throw error
            }
        }

        // MARK: - Output device changes

        /// Once per recorder and never removed: from Swift, removing a listener block reports
        /// success but leaves it in place, so a new one each time would pile up.
        private func watchOutputDevice() {
            guard !isWatchingOutput else { return }
            isWatchingOutput = true
            var addr = Self.address(kAudioHardwarePropertyDefaultSystemOutputDevice)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) {
                [weak self] _, _ in self?.outputDeviceChanged()
            }
        }

        private func outputDeviceChanged() {
            guard isRecording, (try? Self.defaultOutputDeviceUID()) != outputUID else { return }
            stopCapture()
            restart()
        }

        private func restart() {
            guard isRecording, procID == nil else { return }
            do {
                try startCapture { [captured] in captured.resume(sampleRate: $0) }
                log.info("Output device changed while recording")
            } catch {
                log.error("Computer audio lost, trying again: \(error.localizedDescription, privacy: .public)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.restart() }
            }
        }

        /// Returns everything captured since the last drain and clears it.
        public func drain() -> RecordedAudio { captured.drain() }

        /// Stops capturing and returns whatever hasn't been drained yet.
        @discardableResult
        public func stop() -> RecordedAudio {
            isRecording = false
            stopCapture()
            return captured.drain()
        }

        private func stopCapture() {
            if aggregateID != kAudioObjectUnknown {
                if let procID {
                    AudioDeviceStop(aggregateID, procID)
                    AudioDeviceDestroyIOProcID(aggregateID, procID)
                }
                AudioHardwareDestroyAggregateDevice(aggregateID)
            }
            if tapID != kAudioObjectUnknown {
                AudioHardwareDestroyProcessTap(tapID)
            }
            procID = nil
            aggregateID = AudioObjectID(kAudioObjectUnknown)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }

        // MARK: - Audio thread

        /// The tap's audio as mono.
        static func tapAudio(in input: UnsafePointer<AudioBufferList>, interleaved: Bool, channels: Int) -> [Float] {
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            var mono: [Float] = []

            // The tap's buffers come last. If the output device also has a microphone (a headset),
            // that comes before them, and it isn't what we're here for.
            if interleaved {
                // One buffer, channels interleaved frame by frame.
                guard let buffer = buffers.last, let data = buffer.mData else { return [] }
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                let ptr = data.assumingMemoryBound(to: Float.self)
                let frames = count / channels
                mono = [Float](repeating: 0, count: frames)
                for f in 0..<frames {
                    var sum: Float = 0
                    for c in 0..<channels { sum += ptr[f * channels + c] }
                    mono[f] = sum / Float(channels)
                }
            } else {
                // One buffer per channel.
                let valid = buffers.suffix(channels).filter { $0.mData != nil }
                guard let firstBuffer = valid.first else { return [] }
                let frames = Int(firstBuffer.mDataByteSize) / MemoryLayout<Float>.size
                mono = [Float](repeating: 0, count: frames)
                for buffer in valid {
                    let ptr = buffer.mData!.assumingMemoryBound(to: Float.self)
                    let n = min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
                    for i in 0..<n { mono[i] += ptr[i] }
                }
                if valid.count > 1 {
                    let scale = 1 / Float(valid.count)
                    for i in 0..<frames { mono[i] *= scale }
                }
            }
            return mono
        }

        private func append(_ input: UnsafePointer<AudioBufferList>, interleaved: Bool, channels: Int) {
            let mono = Self.tapAudio(in: input, interleaved: interleaved, channels: channels)
            guard !mono.isEmpty else { return }

            var sumSquares: Float = 0
            var nonSilent = false
            for v in mono {
                sumSquares += v * v
                if v != 0 { nonSilent = true }
            }
            captured.append(mono, at: ProcessInfo.processInfo.systemUptime)
            if nonSilent { lock.withLock { heardAudio = true } }
            let rms = (sumSquares / Float(mono.count)).squareRoot()
            onLevel?(min(1, rms * 6))
        }

        // MARK: - Core Audio helpers

        private func check(_ step: String, _ status: OSStatus) throws {
            guard status == noErr else { throw SystemAudioError.coreAudio(step, status) }
        }

        private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
        }

        /// Our own process as a Core Audio object, so the tap can skip our UI sounds.
        private static func ownProcessObject() -> AudioObjectID? {
            var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
            var pid = ProcessInfo.processInfo.processIdentifier
            var object = AudioObjectID(kAudioObjectUnknown)
            var size = UInt32(MemoryLayout<AudioObjectID>.size)
            let status = AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &addr,
                UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object
            )
            return status == noErr && object != kAudioObjectUnknown ? object : nil
        }

        private static func defaultOutputDeviceUID() throws -> String {
            var addr = address(kAudioHardwarePropertyDefaultSystemOutputDevice)
            var device = AudioObjectID(kAudioObjectUnknown)
            var size = UInt32(MemoryLayout<AudioObjectID>.size)
            var status = AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device)
            guard status == noErr else { throw SystemAudioError.coreAudio("find output device", status) }

            var uidAddr = address(kAudioDevicePropertyDeviceUID)
            var uid: Unmanaged<CFString>?
            size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            status = AudioObjectGetPropertyData(device, &uidAddr, 0, nil, &size, &uid)
            guard status == noErr, let uid else { throw SystemAudioError.coreAudio("read output device", status) }
            return uid.takeRetainedValue() as String
        }

        private static func tapFormat(_ tap: AudioObjectID) throws -> AudioStreamBasicDescription {
            var addr = address(kAudioTapPropertyFormat)
            var format = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            let status = AudioObjectGetPropertyData(tap, &addr, 0, nil, &size, &format)
            guard status == noErr else { throw SystemAudioError.coreAudio("read tap format", status) }
            return format
        }
    }
#endif
