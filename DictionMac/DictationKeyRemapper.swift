import DictationCore
import Foundation
import IOKit
import IOKit.hidsystem
import OSLog

/// Turns the MacBook's 🎤 button into F18 so the app can see it.
///
/// macOS normally routes the button straight to Apple Dictation. Remapping it at the HID level
/// (what `hidutil` does) gives us ordinary F18 key-down / key-up events. Remaps don't survive a
/// restart, so this runs every time the app launches, and is undone when the app quits.
@MainActor
enum DictationKeyRemapper {
    private static let logger = Logger(subsystem: "com.dictionapp.mac", category: "remap")
    private static let property = "UserKeyMapping" as CFString
    private static let fromKey = "HIDKeyboardModifierMappingSrc"
    private static let toKey = "HIDKeyboardModifierMappingDst"

    private static let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private static var session = KeyRemapSession()

    static func enable() {
        let devices = connectedDevices()
        apply(session.enable(state(of: devices)), to: devices)
    }

    static func disable() {
        let devices = connectedDevices()
        apply(session.disable(state(of: devices)), to: devices)
    }

    private static func connectedDevices() -> [UInt64: IOHIDServiceClient] {
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        return services.reduce(into: [:]) { result, service in
            if let id = IOHIDServiceClientGetRegistryID(service) as? NSNumber { result[id.uint64Value] = service }
        }
    }

    private static func state(of devices: [UInt64: IOHIDServiceClient]) -> KeyRemapState {
        KeyRemapState(
            allDevices: remaps(IOHIDEventSystemClientCopyProperty(client, property)) ?? [],
            // Devices without a list don't support remapping.
            devices: devices.compactMapValues { remaps(IOHIDServiceClientCopyProperty($0, property)) }
        )
    }

    private static func apply(_ writes: [KeyRemapWrite], to devices: [UInt64: IOHIDServiceClient]) {
        for write in writes {
            let value = write.remaps.map { [fromKey: $0.from, toKey: $0.to] } as CFArray
            let succeeded: Bool
            if let id = write.device {
                guard let device = devices[id] else { continue }
                succeeded = IOHIDServiceClientSetProperty(device, property, value)
            } else {
                succeeded = IOHIDEventSystemClientSetProperty(client, property, value)
            }
            if !succeeded { logger.error("Couldn't change key remaps") }
        }
    }

    private static func remaps(_ value: Any?) -> [KeyRemap]? {
        (value as? [[String: NSNumber]])?.compactMap { entry in
            guard let from = entry[fromKey], let to = entry[toKey] else { return nil }
            return KeyRemap(from: from.uint64Value, to: to.uint64Value)
        }
    }
}
