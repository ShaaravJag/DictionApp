/// One key sending another key's signal, as macOS stores it (HID usages: page << 32 | usage).
public struct KeyRemap: Hashable, Sendable {
    public var from: UInt64
    public var to: UInt64

    public init(from: UInt64, to: UInt64) {
        self.from = from
        self.to = to
    }

    /// The MacBook's 🎤 button (Consumer page 0x0C, usage 0xCF) sending F18 (Keyboard page 0x07, usage 0x6D).
    /// The button shares a key with F5 but has its own signal, so F5 (fn + 🎤) isn't affected.
    public static let dictationButton = KeyRemap(from: 0xC_0000_00CF, to: 0x7_0000_006D)
}

/// Every key remap in effect: the list given to all devices, including ones connected later,
/// and what each connected device uses right now.
public struct KeyRemapState: Equatable, Sendable {
    public var allDevices: [KeyRemap]
    public var devices: [UInt64: [KeyRemap]]

    public init(allDevices: [KeyRemap], devices: [UInt64: [KeyRemap]]) {
        self.allDevices = allDevices
        self.devices = devices
    }
}

/// Replace a device's remaps, or every device's when `device` is nil. Apply in order.
public struct KeyRemapWrite: Equatable, Sendable {
    public var device: UInt64?
    public var remaps: [KeyRemap]
}

/// Turns our remap on and off while leaving everyone else's alone.
///
/// macOS replaces whole lists, and writing the list for all devices also wipes the ones that
/// belong to a single device. So each change is worked out from the current state.
public struct KeyRemapSession: Sendable {
    private let ours: KeyRemap
    /// What the key did before we took it, to put back afterwards.
    private var displacedForAll: KeyRemap?
    /// The same for each device we changed; nil if the key did nothing special there.
    private var displaced: [UInt64: KeyRemap?] = [:]

    public init(_ ours: KeyRemap = .dictationButton) {
        self.ours = ours
    }

    public mutating func enable(_ current: KeyRemapState) -> [KeyRemapWrite] {
        // When ours is already there, keep what we remembered the first time.
        if !current.allDevices.contains(ours) {
            displacedForAll = current.allDevices.first { $0.from == ours.from }
        }
        for (id, remaps) in current.devices where !remaps.contains(ours) {
            displaced.updateValue(remaps.first { $0.from == ours.from }, forKey: id)
        }
        return Self.writes(from: current) { remaps, _ in
            remaps.contains(ours) ? remaps : remaps.filter { $0.from != ours.from } + [ours]
        }
    }

    public func disable(_ current: KeyRemapState) -> [KeyRemapWrite] {
        Self.writes(from: current) { remaps, device in
            guard remaps.contains(ours) else { return remaps }
            // A device connected since then got its list from the one for all devices.
            let earlier = device.flatMap { displaced[$0] } ?? displacedForAll
            return remaps.filter { $0 != ours } + (earlier.map { [$0] } ?? [])
        }
    }

    private static func writes(
        from current: KeyRemapState, change: ([KeyRemap], UInt64?) -> [KeyRemap]
    ) -> [KeyRemapWrite] {
        var result: [KeyRemapWrite] = []
        var devices = current.devices
        let all = change(current.allDevices, nil)
        if all != current.allDevices {
            result.append(KeyRemapWrite(device: nil, remaps: all))
            for id in devices.keys { devices[id] = all }
        }
        for (id, remaps) in current.devices.sorted(by: { $0.key < $1.key }) {
            let wanted = change(remaps, id)
            if wanted != devices[id] { result.append(KeyRemapWrite(device: id, remaps: wanted)) }
        }
        return result
    }
}
