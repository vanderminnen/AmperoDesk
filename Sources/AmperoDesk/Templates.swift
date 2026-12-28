import Foundation

enum OutputRoute: String, CaseIterable, Identifiable {
    case midi = "MIDI jack"
    case bluetooth = "Bluetooth"
    case usb = "USB"
    var id: String { rawValue }
}

struct ControlTemplate: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let bankName: String
    let build: (OutputRoute) -> [FootswitchConfig]

    static func action(_ cc: Int, _ value: Int, route: OutputRoute, channel: Int = 0) -> MidiAction {
        var action = MidiAction(channel: channel, type: .controlChange, data1: cc, data2: value)
        action.toBluetooth = route == .bluetooth
        action.toMIDI = route == .midi
        action.toUSB = route == .usb
        return action
    }

    static func program(_ program: Int, route: OutputRoute, channel: Int = 0) -> MidiAction {
        var action = MidiAction(channel: channel, type: .programChange, data1: program, data2: 0)
        action.toBluetooth = route == .bluetooth
        action.toMIDI = route == .midi
        action.toUSB = route == .usb
        return action
    }

    static func toggle(_ cc: Int, route: OutputRoute, channel: Int = 0) -> FootswitchConfig {
        // Group A sends on, group B sends off. The pedal alternates A/B on each press.
        FootswitchConfig(mode: .toggle,
                         groupA: [action(cc, 127, route: route, channel: channel)],
                         groupB: [action(cc, 0, route: route, channel: channel)])
    }

    static func single(_ cc: Int, _ value: Int = 127, route: OutputRoute, channel: Int = 0) -> FootswitchConfig {
        FootswitchConfig(mode: .single, groupA: [action(cc, value, route: route, channel: channel)], groupB: [])
    }

    static let all: [ControlTemplate] = [
        ControlTemplate(
            id: "stomp-live",
            title: "Stomp Live 4",
            subtitle: "Patch − / Patch + / Stomp↔Patch mode / Tap tempo",
            icon: "bolt.fill",
            bankName: "Stomp Live 4"
        ) { route in
            [
                single(StompCC.patchDown, route: route),
                single(StompCC.patchUp, route: route),
                toggle(StompCC.unitMode, route: route),
                single(StompCC.tapTempo, route: route)
            ]
        },
        ControlTemplate(
            id: "stomp-looper",
            title: "Stomp Looper",
            subtitle: "Rec/Overdub / Play-Stop / Undo-Redo / Clear",
            icon: "repeat",
            bankName: "Stomp Looper"
        ) { route in
            [
                single(StompCC.looperRec, route: route),
                single(StompCC.looperPlay, route: route),
                single(StompCC.looperUndo, route: route),
                single(StompCC.looperClear, route: route)
            ]
        },
        ControlTemplate(
            id: "stomp-scenes",
            title: "Stomp Scenes 1–4",
            subtitle: "Pick scene 1, 2, 3 or 4 in the current patch",
            icon: "square.stack.3d.up.fill",
            bankName: "Stomp Scenes"
        ) { route in
            (1...4).map { scene in
                single(StompCC.scene, scene, route: route)
            }
        },
        ControlTemplate(
            id: "stomp-fx",
            title: "Stomp FX Chain",
            subtitle: "Toggle slots A1, A2, A3 and A4",
            icon: "slider.vertical.3",
            bankName: "Stomp FX A1-A4"
        ) { route in
            (0..<4).map { index in
                toggle(StompCC.slotBase + index, route: route)
            }
        },
        ControlTemplate(
            id: "stomp-footswitches",
            title: "Stomp Footswitches",
            subtitle: "FS1 / FS2 / FS3 effect slots + Tuner",
            icon: "hand.tap.fill",
            bankName: "Stomp FS + Tuner"
        ) { route in
            [
                toggle(StompCC.fs1Slot, route: route),
                toggle(StompCC.fs2Slot, route: route),
                toggle(StompCC.fs3Slot, route: route),
                single(StompCC.tuner, route: route)
            ]
        },
        ControlTemplate(
            id: "stomp-navigate",
            title: "Stomp Navigator",
            subtitle: "Bank − / Bank + / Patch − / Tap tempo",
            icon: "arrow.left.arrow.right",
            bankName: "Stomp Navigator"
        ) { route in
            [
                single(StompCC.bankDown, route: route),
                single(StompCC.bankUp, route: route),
                single(StompCC.patchDown, route: route),
                single(StompCC.tapTempo, route: route)
            ]
        },
        ControlTemplate(
            id: "stomp-studio",
            title: "Stomp Studio",
            subtitle: "Tuner / Rec-Dub / Play-Stop / Tap tempo",
            icon: "waveform",
            bankName: "Stomp Studio"
        ) { route in
            [
                single(StompCC.tuner, route: route),
                single(StompCC.looperRec, route: route),
                single(StompCC.looperPlay, route: route),
                single(StompCC.tapTempo, route: route)
            ]
        }
    ]
}
