import Testing

@testable import DictationCore

@Suite struct KeyRemappingTests {
    let mic = KeyRemap.dictationButton
    let capsToEscape = KeyRemap(from: 0x7_0000_0039, to: 0x7_0000_0029)
    let f19ToF20 = KeyRemap(from: 0x7_0000_006E, to: 0x7_0000_006F)
    let micToMute = KeyRemap(from: KeyRemap.dictationButton.from, to: 0xC_0000_00E2)

    /// Plays writes back the way macOS does: a write for all devices replaces every device's own list.
    func apply(_ writes: [KeyRemapWrite], to state: KeyRemapState) -> KeyRemapState {
        var state = state
        for write in writes {
            if let device = write.device {
                state.devices[device] = write.remaps
            } else {
                state.allDevices = write.remaps
                for id in state.devices.keys { state.devices[id] = write.remaps }
            }
        }
        return state
    }

    @Test func remapsTheMicButtonAndNeverF5() {
        #expect(mic.from == 0xC_0000_00CF)  // Consumer page: the 🎤 button's own signal
        #expect(mic.to == 0x7_0000_006D)  // F18
        let f5: UInt64 = 0x7_0000_003E
        var session = KeyRemapSession()
        let writes = session.enable(KeyRemapState(allDevices: [], devices: [1: []]))
        #expect(writes.allSatisfy { $0.remaps.allSatisfy { $0.from != f5 && $0.to != f5 } })
    }

    @Test func keepsOtherRemapsWhenTurnedOnAndOff() {
        let original = KeyRemapState(allDevices: [capsToEscape], devices: [1: [capsToEscape], 2: [capsToEscape]])
        var session = KeyRemapSession()
        let on = apply(session.enable(original), to: original)
        #expect(on.allDevices == [capsToEscape, mic])
        #expect(on.devices[1] == [capsToEscape, mic])
        #expect(apply(session.disable(on), to: on) == original)
    }

    @Test func keepsRemapsThatBelongToOneDevice() {
        let original = KeyRemapState(allDevices: [], devices: [1: [f19ToF20], 2: []])
        var session = KeyRemapSession()
        let on = apply(session.enable(original), to: original)
        #expect(on.devices[1] == [f19ToF20, mic])
        #expect(on.devices[2] == [mic])
        #expect(apply(session.disable(on), to: on) == original)
    }

    @Test func putsBackAnEarlierMicButtonRemap() {
        let original = KeyRemapState(allDevices: [micToMute], devices: [1: [micToMute], 2: [micToMute, f19ToF20]])
        var session = KeyRemapSession()
        var on = apply(session.enable(original), to: original)
        #expect(on.devices[2]?.contains(micToMute) == false)
        on = apply(session.enable(on), to: on)  // turning it on twice must not forget the original
        let off = apply(session.disable(on), to: on)
        #expect(off.allDevices == [micToMute])
        #expect(Set(off.devices[2] ?? []) == [micToMute, f19ToF20])
    }

    @Test func putsBackTheSharedRemapOnAKeyboardConnectedLater() {
        let original = KeyRemapState(allDevices: [micToMute], devices: [1: [micToMute], 2: []])
        var session = KeyRemapSession()
        var on = apply(session.enable(original), to: original)
        on.devices[3] = on.allDevices  // a new keyboard gets the shared list
        let off = apply(session.disable(on), to: on)
        #expect(off.devices == [1: [micToMute], 2: [], 3: [micToMute]])
    }

    @Test func leavesChangesMadeWhileRunningAlone() {
        var session = KeyRemapSession()
        let start = KeyRemapState(allDevices: [], devices: [1: []])
        var on = apply(session.enable(start), to: start)
        on.devices[1]?.append(f19ToF20)
        #expect(apply(session.disable(on), to: on).devices[1] == [f19ToF20])

        on.devices[1] = [micToMute]  // another tool took the button over
        #expect(apply(session.disable(on), to: on).devices[1] == [micToMute])
    }

    @Test func writesNothingWhenNothingChanges() {
        let on = KeyRemapState(allDevices: [mic], devices: [1: [mic]])
        var session = KeyRemapSession()
        #expect(session.enable(on).isEmpty)
        #expect(session.disable(KeyRemapState(allDevices: [], devices: [1: [f19ToF20]])).isEmpty)
    }

    @Test func removesARemapLeftBehindByACrash() {
        let leftover = KeyRemapState(allDevices: [mic], devices: [1: [mic]])
        #expect(apply(KeyRemapSession().disable(leftover), to: leftover).devices[1] == [])
    }
}
