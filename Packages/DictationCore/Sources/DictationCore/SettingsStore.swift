import Foundation

/// The saved settings: their names, defaults, and how each is stored.
/// Names and formats must not change, or existing settings are lost.
public final class SettingsStore {
    private let defaults: UserDefaults

    public init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            // The MacBook's 🎤 button.
            "hotkeyTrigger": "dictationKey",
            "removeFillers": true, "playSounds": true, "spokenPunctuation": true,
            "smartSpacing": true, "numbersAsDigits": true,
            // You text in lowercase in Messages.
            "appStyles": ["com.apple.MobileSMS": WritingStyle.casual.rawValue],
        ])
    }

    /// Raw name of the key you hold to dictate.
    public var trigger: String {
        get { defaults.string(forKey: "hotkeyTrigger") ?? "" }
        set { defaults.set(newValue, forKey: "hotkeyTrigger") }
    }

    public var model: ParakeetModel {
        get { ParakeetModel(rawValue: defaults.string(forKey: "speechModel") ?? "") ?? .ultra }
        set { defaults.set(newValue.rawValue, forKey: "speechModel") }
    }

    public var removeFillers: Bool {
        get { defaults.bool(forKey: "removeFillers") }
        set { defaults.set(newValue, forKey: "removeFillers") }
    }

    public var spokenPunctuation: Bool {
        get { defaults.bool(forKey: "spokenPunctuation") }
        set { defaults.set(newValue, forKey: "spokenPunctuation") }
    }

    public var numbersAsDigits: Bool {
        get { defaults.bool(forKey: "numbersAsDigits") }
        set { defaults.set(newValue, forKey: "numbersAsDigits") }
    }

    public var smartSpacing: Bool {
        get { defaults.bool(forKey: "smartSpacing") }
        set { defaults.set(newValue, forKey: "smartSpacing") }
    }

    public var playSounds: Bool {
        get { defaults.bool(forKey: "playSounds") }
        set { defaults.set(newValue, forKey: "playSounds") }
    }

    public var useContactNames: Bool {
        get { defaults.bool(forKey: "useContactNames") }
        set { defaults.set(newValue, forKey: "useContactNames") }
    }

    public var includeComputerAudio: Bool {
        get { defaults.bool(forKey: "includeComputerAudio") }
        set { defaults.set(newValue, forKey: "includeComputerAudio") }
    }

    public var inputDeviceUID: String? {
        get { defaults.string(forKey: "inputDeviceUID") }
        set { defaults.set(newValue, forKey: "inputDeviceUID") }
    }

    /// Remembered so the menu can name the microphone while it's disconnected.
    public var inputDeviceName: String? {
        get { defaults.string(forKey: "inputDeviceName") }
        set { defaults.set(newValue, forKey: "inputDeviceName") }
    }

    /// Bundle ID → style. Apps not listed use Standard.
    public var appStyles: [String: WritingStyle] {
        get {
            let stored = defaults.dictionary(forKey: "appStyles") as? [String: String] ?? [:]
            return stored.compactMapValues(WritingStyle.init(rawValue:))
        }
        set { defaults.set(newValue.mapValues(\.rawValue), forKey: "appStyles") }
    }
}
