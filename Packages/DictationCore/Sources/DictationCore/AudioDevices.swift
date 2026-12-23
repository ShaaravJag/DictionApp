#if os(macOS)
    import CoreAudio
    import Foundation

    /// A microphone (any device with input channels).
    public struct InputDevice: Identifiable, Hashable, Sendable {
        /// Stable across reconnects and reboots; what we save.
        public let uid: String
        public let name: String
        public var id: String { uid }
    }

    /// Lists microphones and tells you when they connect or disconnect.
    public enum AudioDevices {
        /// An ID for the device `SystemAudioRecorder` makes. `isOwn` recognizes it, so the device
        /// isn't offered as a microphone.
        static func newOwnUID() -> String { "DictionApp-\(UUID().uuidString)" }

        static func isOwn(_ uid: String) -> Bool { uid.hasPrefix("DictionApp-") }

        public static func inputs() -> [InputDevice] {
            var addr = address(kAudioHardwarePropertyDevices)
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr
            else { return [] }
            var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
            guard
                AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr
            else { return [] }

            return ids.compactMap { id in
                guard hasInput(id), let uid = string(id, kAudioDevicePropertyDeviceUID),
                    let name = string(id, kAudioObjectPropertyName),
                    !isOwn(uid)
                else { return nil }
                return InputDevice(uid: uid, name: name)
            }
        }

        public static func deviceID(forUID uid: String) -> AudioDeviceID? {
            var addr = address(kAudioHardwarePropertyTranslateUIDToDevice)
            var cfUID = uid as CFString
            var device = AudioDeviceID(kAudioObjectUnknown)
            var size = UInt32(MemoryLayout<AudioDeviceID>.size)
            let status = withUnsafeMutablePointer(to: &cfUID) { ptr in
                AudioObjectGetPropertyData(
                    AudioObjectID(kAudioObjectSystemObject), &addr,
                    UInt32(MemoryLayout<CFString>.size), ptr, &size, &device
                )
            }
            guard status == noErr, device != kAudioObjectUnknown, hasInput(device) else { return nil }
            return device
        }

        public static func name(of device: AudioDeviceID) -> String? {
            string(device, kAudioObjectPropertyName)
        }

        /// The Mac's current default microphone.
        public static func defaultInputName() -> String? {
            var addr = address(kAudioHardwarePropertyDefaultInputDevice)
            var device = AudioDeviceID(kAudioObjectUnknown)
            var size = UInt32(MemoryLayout<AudioDeviceID>.size)
            guard
                AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device)
                    == noErr
            else { return nil }
            return name(of: device)
        }

        /// Calls `handler` on the main queue whenever devices are added or removed.
        public static func observeChanges(_ handler: @escaping @Sendable () -> Void) {
            var addr = address(kAudioHardwarePropertyDevices)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { _, _ in
                handler()
            }
            var defaultAddr = address(kAudioHardwarePropertyDefaultInputDevice)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, .main) { _, _ in
                handler()
            }
        }

        // MARK: - Helpers

        private static func address(
            _ selector: AudioObjectPropertySelector,
            scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
        ) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        }

        private static func hasInput(_ device: AudioObjectID) -> Bool {
            var addr = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)
            var size: UInt32 = 0
            return AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr && size > 0
        }

        private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
            var addr = address(selector)
            var value: Unmanaged<CFString>?
            var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value) == noErr, let value else {
                return nil
            }
            return value.takeRetainedValue() as String
        }
    }
#endif
