import DictationCore
import Foundation
import OSLog
import ServiceManagement

/// Everything you can change in the menu. Changes are saved right away.
@MainActor
final class AppSettings: ObservableObject {
    /// Called after a change that something has to act on.
    var onTriggerChange: (() -> Void)?
    var onModelChange: (() -> Void)?
    var onUseContactNamesChange: (() -> Void)?

    @Published var trigger: HotkeyTrigger {
        didSet {
            store.trigger = trigger.rawValue
            onTriggerChange?()
        }
    }

    @Published var model: ParakeetModel {
        didSet {
            guard model != oldValue else { return }
            store.model = model
            onModelChange?()
        }
    }

    @Published var removeFillers: Bool { didSet { store.removeFillers = removeFillers } }

    /// Say "comma", "question mark", "new line"… (automatic punctuation stays on regardless).
    @Published var spokenPunctuation: Bool { didSet { store.spokenPunctuation = spokenPunctuation } }

    /// "six" -> 6, "three a m" -> 3am, "five dollars" -> $5.
    @Published var numbersAsDigits: Bool { didSet { store.numbersAsDigits = numbersAsDigits } }

    /// Look at the text around the cursor to add spaces and fix capitalization.
    @Published var smartSpacing: Bool { didSet { store.smartSpacing = smartSpacing } }

    @Published var playSounds: Bool { didSet { store.playSounds = playSounds } }

    /// Recognize names from Contacts. Turning it on asks for Contacts access once.
    @Published var useContactNames: Bool {
        didSet {
            guard useContactNames != oldValue else { return }
            store.useContactNames = useContactNames
            onUseContactNamesChange?()
        }
    }

    /// Also record what the Mac is playing, in dictation and in Meeting Mode.
    @Published var includeComputerAudio: Bool { didSet { store.includeComputerAudio = includeComputerAudio } }

    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            guard launchAtLogin != oldValue else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                logger.error("Launch at login: \(error.localizedDescription, privacy: .public)")
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }

    private let store: SettingsStore
    private let logger = Logger(subsystem: "com.dictionapp.mac", category: "settings")

    init(store: SettingsStore = SettingsStore()) {
        self.store = store
        trigger = HotkeyTrigger(rawValue: store.trigger) ?? .dictationKey
        model = store.model
        removeFillers = store.removeFillers
        spokenPunctuation = store.spokenPunctuation
        numbersAsDigits = store.numbersAsDigits
        smartSpacing = store.smartSpacing
        playSounds = store.playSounds
        useContactNames = store.useContactNames
        includeComputerAudio = store.includeComputerAudio
        inputDeviceUID = store.inputDeviceUID
        appStyles = store.appStyles
        AudioDevices.observeChanges { [weak self] in
            Task { @MainActor in self?.inputDevices = AudioDevices.inputs() }
        }
    }

    // MARK: - Microphone

    /// Microphones connected right now.
    @Published private(set) var inputDevices: [InputDevice] = AudioDevices.inputs()

    /// The chosen microphone; nil = the Mac's default. Falls back to the default when it's not connected.
    @Published var inputDeviceUID: String? {
        didSet {
            store.inputDeviceUID = inputDeviceUID
            store.inputDeviceName = inputDevices.first { $0.uid == inputDeviceUID }?.name
        }
    }

    /// "Using MacBook Pro Microphone (AirPods not connected)" when the chosen mic is missing.
    var micFallbackNote: String? {
        guard let inputDeviceUID, !inputDevices.contains(where: { $0.uid == inputDeviceUID }) else { return nil }
        let saved = store.inputDeviceName ?? "Your chosen microphone"
        let current = AudioDevices.defaultInputName() ?? "the default microphone"
        return "Using \(current) (\(saved) not connected)"
    }

    // MARK: - Per-app writing styles

    /// Bundle ID → style. Apps not listed use Standard.
    @Published private(set) var appStyles: [String: WritingStyle]

    func style(for bundleID: String?) -> WritingStyle {
        guard let bundleID else { return .standard }
        return appStyles[bundleID] ?? .standard
    }

    func setStyle(_ style: WritingStyle, for bundleID: String) {
        appStyles[bundleID] = style == .standard ? nil : style
        store.appStyles = appStyles
    }
}
