import SwiftUI

// MARK: - Ampero Control footswitch targets

/// What a footswitch of the Ampero Control sends to the Stomp, as the wizard
/// and the right-click menu of the Control footswitches pick it.
enum ControlFSChoice: Equatable {
    case none
    case slot(Int)
    case looper(StompLooperKey)
    case function(String)
    case rhythm(Int)
    case patch(Int)
}

/// How the Control footswitch itself works. The names on the Ampero
/// Control page are Toggle, Single, Momentary and Hold.
enum ControlSwitchKind: String, CaseIterable, Identifiable {
    case onOff, single, momentary, hold, cc

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onOff: return "On / off (Toggle)"
        case .single: return "One message (Single)"
        case .momentary: return "Hold to act (Momentary)"
        case .hold: return "Press once, hold to repeat (Hold)"
        case .cc: return "Custom CC"
        }
    }

    var explain: String {
        switch self {
        case .onOff:
            return "Press once and it sends ON (value 127). Press again and it sends OFF (value 0). Good for an effect: the first press turns it on, the next turns it off."
        case .single:
            return "Each press sends the same one message. Good for a patch, a scene, a looper key or a drum rhythm."
        case .momentary:
            return "ON (value 127) goes out while you hold the switch down. OFF (value 0) goes out when you let go. The effect stays on only while you hold."
        case .hold:
            return "A quick press sends the message once. Hold the switch down and the message repeats over and over. Good for stepping patches or banks, or for Tap tempo."
        case .cc:
            return "Send a Control Change that you pick: a number (0–127) and a value (0–127). Use it for a Stomp function that is not in the list."
        }
    }

    var icon: String {
        switch self {
        case .onOff: return "power"
        case .single: return "1.circle"
        case .momentary: return "hand.tap"
        case .hold: return "repeat"
        case .cc: return "slider.horizontal.3"
        }
    }

    var color: Color {
        switch self {
        case .onOff: return Palette.accent
        case .single: return Palette.teal
        case .momentary: return Palette.green
        case .hold: return Palette.violet
        case .cc: return Palette.accent
        }
    }
}

/// A custom Control Change number and value that the user picks.
struct ControlCustomCC: Equatable {
    var number: Int = 48
    var value: Int = 127
}

/// One Stomp function a Control footswitch can send, with its common name.
struct ControlStompFunction: Identifiable {
    let id: String
    let name: String
    let detail: String
    let cc: Int
    let value: Int
    let toggle: Bool
    let icon: String
    let color: Color
}

/// The Stomp functions a Control footswitch can send, and the helpers that
/// turn a choice into the footswitch setup of an Ampero Control bank.
enum ControlFSTargets {
    static let functions: [ControlStompFunction] = [
        ControlStompFunction(id: "tap", name: "Tap tempo", detail: "Tap the tempo", cc: StompCC.tapTempo, value: 127, toggle: false, icon: "hand.tap", color: Palette.accent),
        ControlStompFunction(id: "tuner", name: "Tuner", detail: "Tuner on / off", cc: StompCC.tuner, value: 127, toggle: true, icon: "tuningfork", color: Palette.teal),
        ControlStompFunction(id: "looperMenu", name: "Looper page", detail: "Open / close the looper", cc: StompCC.looperMenu, value: 127, toggle: true, icon: "repeat", color: Palette.muted),
        ControlStompFunction(id: "undo", name: "Undo / Redo", detail: "Last overdub", cc: StompCC.looperUndo, value: 127, toggle: false, icon: "arrow.uturn.backward", color: Palette.violet),
        ControlStompFunction(id: "halfSpeed", name: "Looper ½ Speed", detail: "Half speed on / off", cc: StompCC.looperSpeed, value: 127, toggle: true, icon: "speedometer", color: Palette.violet),
        ControlStompFunction(id: "reverse", name: "Looper Reverse", detail: "Reverse on / off", cc: StompCC.looperReverse, value: 127, toggle: true, icon: "arrow.uturn.left", color: Palette.violet),
        ControlStompFunction(id: "drumMenu", name: "Drum machine", detail: "Open / close the drum page", cc: StompCC.drumMenu, value: 127, toggle: true, icon: "metronome", color: Palette.accent),
        ControlStompFunction(id: "drumPlay", name: "Drum play / stop", detail: "Start / stop the drums", cc: StompCC.drumPlay, value: 127, toggle: true, icon: "play.fill", color: Palette.green),
        ControlStompFunction(id: "patchDown", name: "Patch −", detail: "Previous patch", cc: StompCC.patchDown, value: 127, toggle: false, icon: "chevron.left", color: Palette.text),
        ControlStompFunction(id: "patchUp", name: "Patch +", detail: "Next patch", cc: StompCC.patchUp, value: 127, toggle: false, icon: "chevron.right", color: Palette.text),
        ControlStompFunction(id: "bankDown", name: "Bank −", detail: "Previous Stomp bank", cc: StompCC.bankDown, value: 127, toggle: false, icon: "chevron.left.2", color: Palette.text),
        ControlStompFunction(id: "bankUp", name: "Bank +", detail: "Next Stomp bank", cc: StompCC.bankUp, value: 127, toggle: false, icon: "chevron.right.2", color: Palette.text),
        ControlStompFunction(id: "scene2", name: "Scene 2", detail: "Scene 2 of this patch", cc: 25, value: 2, toggle: false, icon: "square.stack.3d.up", color: Palette.teal),
        ControlStompFunction(id: "scene3", name: "Scene 3", detail: "Scene 3 of this patch", cc: 25, value: 3, toggle: false, icon: "square.stack.3d.up", color: Palette.teal)
    ]

    static func function(_ id: String) -> ControlStompFunction? {
        functions.first { $0.id == id }
    }

    /// The footswitch setup for a switch type: switch mode plus its messages.
    /// nil when the choice has nothing to send.
    static func buildConfig(choice: ControlFSChoice, kind: ControlSwitchKind, custom: ControlCustomCC) -> FootswitchConfig? {
        if kind == .cc {
            return ControlTemplate.single(custom.number, custom.value, route: .midi)
        }
        switch choice {
        case .none:
            return nil
        case .slot(let slot):
            let cc = StompCC.slotBase + slot
            switch kind {
            case .onOff: return AmperoControlBLE.config(cc: cc, on: 127, off: 0, mode: .toggle)
            case .momentary: return AmperoControlBLE.config(cc: cc, on: 127, off: 0, mode: .momentary)
            default: return AmperoControlBLE.config(cc: cc, on: 127, off: 0, mode: .single)
            }
        case .looper(let key):
            guard kind != .hold else { return nil }
            return AmperoControlBLE.config(cc: key.cc, on: key.value, off: 0, mode: .single)
        case .function(let id):
            guard let f = function(id) else { return nil }
            switch kind {
            case .onOff:
                return AmperoControlBLE.config(cc: f.cc, on: 127, off: 0, mode: .toggle)
            case .momentary:
                guard f.toggle else { return nil }
                return AmperoControlBLE.config(cc: f.cc, on: 127, off: 0, mode: .momentary)
            case .hold:
                guard !f.toggle else { return nil }
                return AmperoControlBLE.config(cc: f.cc, on: f.value, off: f.value, mode: .hold)
            default:
                return AmperoControlBLE.config(cc: f.cc, on: f.value, off: 0, mode: .single)
            }
        case .rhythm(let number):
            let kindMode: FootswitchMode = kind == .hold ? .hold : .single
            return AmperoControlBLE.config(cc: StompCC.drumRhythm, on: number, off: number, mode: kindMode)
        case .patch(let patch):
            return FootswitchConfig(mode: .single,
                                    groupA: [ControlTemplate.action(0, patch / 128, route: .midi),
                                             ControlTemplate.program(patch % 128, route: .midi)],
                                    groupB: [])
        }
    }

    /// The CC and its ON / OFF values when a target can send two values
    /// (an effect slot or a Stomp function that turns on and off), else nil.
    static func pairInfo(_ choice: ControlFSChoice) -> (cc: Int, on: Int, off: Int)? {
        switch choice {
        case .slot(let slot):
            return (StompCC.slotBase + slot, 127, 0)
        case .function(let id):
            guard let f = function(id), f.toggle else { return nil }
            return (f.cc, 127, 0)
        default:
            return nil
        }
    }

    /// The one message a hold can repeat, or nil when Hold does not fit the target.
    static func holdMessage(_ choice: ControlFSChoice) -> (cc: Int, value: Int)? {
        switch choice {
        case .function(let id):
            guard let f = function(id), !f.toggle else { return nil }
            return (f.cc, f.value)
        case .rhythm(let number):
            return (StompCC.drumRhythm, number)
        default:
            return nil
        }
    }

    /// The switch types that make sense for a target.
    static func availableKinds(_ choice: ControlFSChoice) -> [ControlSwitchKind] {
        switch choice {
        case .none:
            return []
        case .slot:
            return [.onOff, .single, .momentary, .cc]
        case .function:
            return pairInfo(choice) != nil ? [.onOff, .single, .momentary, .cc] : [.single, .hold, .cc]
        case .patch, .looper:
            return [.single, .cc]
        case .rhythm:
            return [.single, .hold, .cc]
        }
    }

    static func defaultKind(_ choice: ControlFSChoice) -> ControlSwitchKind {
        availableKinds(choice).first ?? .single
    }

    static func patchLabel(_ patch: Int) -> String {
        String(format: "P%02d-%d", patch / 3, patch % 3 + 1)
    }

    /// The footswitches that chose the message `fs` sends now.
    static func currentChoice(_ fs: Int, bank: ControlBank, control: AmperoControlBLE) -> ControlFSChoice? {
        if let slot = control.slot(ofFootswitch: fs, in: bank) { return .slot(slot) }
        if let key = control.looperKey(ofFootswitch: fs, in: bank) { return .looper(key) }
        if let patch = control.patch(ofFootswitch: fs, in: bank) { return .patch(patch) }
        guard let sent = control.stompCC(ofFootswitch: fs, in: bank) else { return nil }
        if sent.cc == StompCC.drumRhythm { return .rhythm(sent.value) }
        if let f = functions.first(where: { $0.cc == sent.cc }) { return .function(f.id) }
        return nil
    }
}

// MARK: - Right-click menu of an Ampero Control footswitch

/// Right-click menu of a footswitch of the Ampero Control: pick any message
/// the Control can send to the Stomp (effect slot on/off, looper key, drum
/// machine, patch, Stomp function, or a free MIDI message). It works on bank
/// `bankIndex`: the open bank or a saved bank. The menu is used on the Link
/// Pedals map rows and on the Ampero Control picture of the Stomp page.
/// The change goes to the bank in the app. Push the bank to the Ampero
/// Control to store it on the pedal.
struct ControlFSMenu: View {
    @ObservedObject var control: AmperoControlBLE
    @ObservedObject var midi: StompMIDI
    let fs: Int
    let bankIndex: Int

    private var bank: ControlBank {
        control.savedBank(bankIndex) ?? control.bank
    }

    private func slotTitle(_ slot: Int) -> String {
        let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
        return "\(AmperoControlBLE.slotLabel(slot)) · \(name.isEmpty ? "Effect" : name)"
    }

    private var patchChoices: [Int] {
        let start = (midi.currentPresetNumber ?? 0) / 3
        return Array((start * 3)..<(start * 3 + 3))
    }

    /// True when footswitch `fs` sends something in this bank.
    private var hasMessage: Bool {
        let bank = bank
        if control.slot(ofFootswitch: fs, in: bank) != nil { return true }
        if control.looperKey(ofFootswitch: fs, in: bank) != nil { return true }
        if control.patch(ofFootswitch: fs, in: bank) != nil { return true }
        if control.stompCC(ofFootswitch: fs, in: bank) != nil { return true }
        guard bank.footswitches.indices.contains(fs) else { return false }
        let switchConfig = bank.footswitches[fs]
        return !(switchConfig.groupA + switchConfig.groupB).isEmpty
    }

    private func setSwitch(_ choice: ControlFSChoice, kind: ControlSwitchKind, custom: ControlCustomCC = ControlCustomCC()) {
        guard let config = ControlFSTargets.buildConfig(choice: choice, kind: kind, custom: custom) else { return }
        control.updateBank(bankIndex) { bank in
            guard bank.footswitches.indices.contains(fs) else { return }
            bank.footswitches[fs] = config
        }
    }

    /// Write one free MIDI message (not a Stomp command) to footswitch `fs`: a
    /// Program Change or a Control Change on the MIDI jack.
    private func setFreeSwitch(type: MidiActionType, data1: Int, data2: Int = 0) {
        let config = AmperoControlBLE.freeConfig(type: type, channel: 0, data1: data1, data2: data2, route: .midi)
        control.updateBank(bankIndex) { bank in
            guard bank.footswitches.indices.contains(fs) else { return }
            bank.footswitches[fs] = config
        }
    }

    /// Take footswitch `fs` off the bank and leave it empty.
    private func clearSwitch() {
        control.updateBank(bankIndex) { bank in
            guard bank.footswitches.indices.contains(fs) else { return }
            bank.footswitches[fs] = FootswitchConfig()
        }
    }

    var body: some View {
        let bank = bank
        let bankLabel = bank.name.isEmpty ? "No name" : bank.name
        Section("Footswitch \(fs + 1) · bank \(bank.index + 1) · \(bankLabel)") {
            Menu("Effect on the Stomp · on / off (Toggle)") {
                ForEach(0..<12, id: \.self) { slot in
                    Button(slotTitle(slot)) { setSwitch(.slot(slot), kind: .onOff) }
                }
            }
            Menu("Effect on the Stomp · hold to act (Momentary)") {
                ForEach(0..<12, id: \.self) { slot in
                    Button(slotTitle(slot)) { setSwitch(.slot(slot), kind: .momentary) }
                }
            }
            Menu("Effect on the Stomp · one message (Single)") {
                ForEach(0..<12, id: \.self) { slot in
                    Button(slotTitle(slot)) { setSwitch(.slot(slot), kind: .single) }
                }
            }
            Menu("Looper key") {
                Button("Looper REC / DUB · CC 63 = 127") { setSwitch(.looper(.rec), kind: .single) }
                Button("Looper PLAY · CC 64 = 127") { setSwitch(.looper(.play), kind: .single) }
                Button("Looper STOP · CC 64 = 0") { setSwitch(.looper(.stop), kind: .single) }
            }
            Menu("Drum machine") {
                Button("Drum play / stop (Toggle)") { setSwitch(.function("drumPlay"), kind: .onOff) }
                Button("Drum page (Toggle)") { setSwitch(.function("drumMenu"), kind: .onOff) }
                Menu("Drum rhythm · one rhythm") {
                    ForEach(StompDrumRhythm.genres, id: \.self) { genre in
                        Menu(genre) {
                            ForEach(StompDrumRhythm.rhythms(in: genre)) { rhythm in
                                Button(rhythm.menuTitle) { setSwitch(.rhythm(rhythm.id), kind: .single) }
                            }
                        }
                    }
                }
            }
            Menu("Patch of the Stomp bank") {
                ForEach(patchChoices, id: \.self) { patch in
                    Button("Patch \(ControlFSTargets.patchLabel(patch)) · CC 0 = \(patch / 128) + PC \(patch % 128)") {
                        setSwitch(.patch(patch), kind: .single)
                    }
                }
            }
            Menu("Stomp function") {
                ForEach(ControlFSTargets.functions) { f in
                    Button("\(f.name) · \(f.detail)") {
                        setSwitch(.function(f.id), kind: f.toggle ? .onOff : .single)
                    }
                }
            }
            Menu("Step or repeat (Single / Hold)") {
                ForEach(ControlFSTargets.functions.filter { !$0.toggle }) { f in
                    Button("\(f.name) · one message (Single)") {
                        setSwitch(.function(f.id), kind: .single)
                    }
                    Button("\(f.name) · hold to repeat (Hold)") {
                        setSwitch(.function(f.id), kind: .hold)
                    }
                }
            }
            Menu("MIDI only · send to another device, not the Stomp") {
                ForEach([0, 1, 2], id: \.self) { program in
                    Button("Program Change \(program)\(program == 0 ? " (amp patch 00)" : "") · channel 1 · MIDI jack") {
                        setFreeSwitch(type: .programChange, data1: program)
                    }
                }
                Menu("Other program (0–127)") {
                    ForEach(0..<128, id: \.self) { program in
                        Button("Program Change \(program)") {
                            setFreeSwitch(type: .programChange, data1: program)
                        }
                    }
                }
                Divider()
                Button("Control Change 80 = 127 · channel 1 · MIDI jack") {
                    setFreeSwitch(type: .controlChange, data1: 80, data2: 127)
                }
            }
            if let current = ControlFSTargets.currentChoice(fs, bank: bank, control: control) {
                Menu("Switch type of this message") {
                    ForEach(ControlFSTargets.availableKinds(current).filter { $0 != .cc }) { kind in
                        Button(kind.title) { setSwitch(current, kind: kind) }
                    }
                }
            }
            Divider()
            Button("Clear footswitch \(fs + 1) (leave empty)") { clearSwitch() }
                .disabled(!hasMessage)
        }
    }
}
