import Foundation
import Testing

@testable import DictationCore

@Suite struct SettingsStoreTests {
    /// An empty, throwaway settings store.
    func emptyDefaults() -> UserDefaults {
        let name = "SettingsStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func firstLaunchUsesTheMicButtonAndTheUsualDefaults() {
        let store = SettingsStore(emptyDefaults())
        #expect(store.trigger == "dictationKey")
        #expect(store.model == .ultra)
        #expect(store.removeFillers && store.spokenPunctuation && store.numbersAsDigits)
        #expect(store.smartSpacing && store.playSounds)
        #expect(!store.useContactNames && !store.includeComputerAudio)
        #expect(store.inputDeviceUID == nil)
        #expect(store.appStyles == ["com.apple.MobileSMS": .casual])
    }

    /// Keys and values exactly as version 0.1.0 saved them.
    @Test func readsSettingsSavedByEarlierVersions() {
        let defaults = emptyDefaults()
        defaults.set("rightOption", forKey: "hotkeyTrigger")
        defaults.set("v2", forKey: "speechModel")
        defaults.set(false, forKey: "removeFillers")
        defaults.set(false, forKey: "spokenPunctuation")
        defaults.set(false, forKey: "smartSpacing")
        defaults.set(false, forKey: "numbersAsDigits")
        defaults.set(false, forKey: "playSounds")
        defaults.set(true, forKey: "useContactNames")
        defaults.set(true, forKey: "includeComputerAudio")
        defaults.set("mic-uid", forKey: "inputDeviceUID")
        defaults.set("Desk Mic", forKey: "inputDeviceName")
        defaults.set(["com.example.chat": "casual", "com.example.old": "unknown"], forKey: "appStyles")

        let store = SettingsStore(defaults)
        #expect(store.trigger == "rightOption")
        #expect(store.model == .v2)
        #expect(!store.removeFillers && !store.spokenPunctuation && !store.numbersAsDigits)
        #expect(!store.smartSpacing && !store.playSounds)
        #expect(store.useContactNames && store.includeComputerAudio)
        #expect(store.inputDeviceUID == "mic-uid")
        #expect(store.inputDeviceName == "Desk Mic")
        #expect(store.appStyles == ["com.example.chat": .casual])
    }

    @Test func savesUnderTheSameKeys() {
        let defaults = emptyDefaults()
        let store = SettingsStore(defaults)
        store.trigger = "fn"
        store.model = .v3
        store.numbersAsDigits = false
        store.appStyles = ["com.example.chat": .casual]
        store.inputDeviceUID = "mic-uid"
        #expect(defaults.string(forKey: "hotkeyTrigger") == "fn")
        #expect(defaults.string(forKey: "speechModel") == "v3")
        #expect(defaults.object(forKey: "numbersAsDigits") as? Bool == false)
        #expect(defaults.dictionary(forKey: "appStyles") as? [String: String] == ["com.example.chat": "casual"])
        store.inputDeviceUID = nil
        #expect(defaults.string(forKey: "inputDeviceUID") == nil)
    }

    @Test func unknownModelFallsBackToTheDefault() {
        let defaults = emptyDefaults()
        defaults.set("retired-model", forKey: "speechModel")
        #expect(SettingsStore(defaults).model == .ultra)
    }
}
