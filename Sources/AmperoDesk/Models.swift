import Foundation

// MARK: - Ampero Control data model

enum FootswitchMode: String, CaseIterable, Codable, Identifiable {
    case single = "Single"
    case toggle = "Toggle"
    case momentary = "Momentary"
    case hold = "Hold"

    var id: String { rawValue }

    var explanation: String {
        switch self {
        case .single: return "Sends group A when you release the switch."
        case .toggle: return "Alternates group A and B on each release."
        case .momentary: return "Sends group A on press and group B on release."
        case .hold: return "Repeats group B while held. A single press sends group A."
        }
    }
}

enum MidiActionType: String, CaseIterable, Codable, Identifiable {
    case controlChange = "CC"
    case programChange = "PC"
    case noteOn = "Note On"
    case noteOff = "Note Off"

    var id: String { rawValue }
    var secondByteLabel: String {
        switch self {
        case .controlChange: return "Value"
        case .programChange: return "—"
        case .noteOn, .noteOff: return "Velocity"
        }
    }
}

struct MidiAction: Identifiable, Codable, Equatable {
    var id = UUID()
    var channel: Int = 0          // 0...15, 16 = Omni in the device
    var type: MidiActionType = .controlChange
    var data1: Int = 0            // controller / program / note
    var data2: Int = 0            // value / velocity
    var toBluetooth: Bool = true
    var toUSB: Bool = false
    var toMIDI: Bool = false
    var interval: Int = 100       // milliseconds, used by Hold mode

    init(channel: Int = 0, type: MidiActionType = .controlChange, data1: Int = 0,
         data2: Int = 0, toBluetooth: Bool = true, toUSB: Bool = false,
         toMIDI: Bool = false, interval: Int = 100) {
        self.channel = channel
        self.type = type
        self.data1 = data1
        self.data2 = data2
        self.toBluetooth = toBluetooth
        self.toUSB = toUSB
        self.toMIDI = toMIDI
        self.interval = interval
    }

    var summary: String {
        let ch = channel == 16 ? "Omni" : "Ch \(channel + 1)"
        switch type {
        case .programChange:
            return "\(ch) · PC \(data1)"
        case .controlChange:
            return "\(ch) · CC \(data1) = \(data2)"
        case .noteOn:
            return "\(ch) · Note \(data1) on, vel \(data2)"
        case .noteOff:
            return "\(ch) · Note \(data1) off, vel \(data2)"
        }
    }

    func clamped() -> MidiAction {
        var copy = self
        copy.channel = min(max(channel, 0), 16)
        copy.data1 = min(max(data1, 0), 127)
        copy.data2 = min(max(data2, 0), 127)
        copy.interval = min(max(interval, 1), 5000)
        return copy
    }
}

struct FootswitchConfig: Codable, Equatable {
    var mode: FootswitchMode = .single
    var groupA: [MidiAction] = []
    var groupB: [MidiAction] = []

    /// Single mode has one message group. Hold uses A for a single press and B for the repeated hold.
    var usesGroupB: Bool {
        mode != .single
    }

    var groupALabel: String {
        switch mode {
        case .single: return "Messages"
        case .toggle: return "Group A (first press)"
        case .momentary: return "Group A (press)"
        case .hold: return "Group A (single press)"
        }
    }

    var groupBLabel: String {
        switch mode {
        case .single: return "Group B"
        case .toggle: return "Group B (second press)"
        case .momentary: return "Group B (release)"
        case .hold: return "Group B (hold repeat)"
        }
    }
}

struct ControlBank: Codable, Equatable {
    var index: Int                  // 0...99, shown as 1...100
    var name: String = "New bank"
    var note: String = ""
    var footswitches: [FootswitchConfig] = Array(repeating: FootswitchConfig(), count: 4)

    static func empty(index: Int) -> ControlBank {
        var bank = ControlBank(index: index)
        bank.footswitches = Array(repeating: FootswitchConfig(), count: 4)
        return bank
    }
}

struct LogEntry: Identifiable, Equatable {
    let id = UUID()
    let time = Date()
    let direction: String
    let text: String
}

enum AppSection: String, CaseIterable, Identifiable {
    case control = "Ampero Control"
    case link = "Link Pedals"
    case stomp = "Ampero II Stomp"
    case bridge = "MIDI Bridge"
    case tone3000 = "Tone3000"
    case library = "My Library"
    case advanced = "Advanced"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .control: return "slider.horizontal.3"
        case .link: return "wand.and.stars"
        case .stomp: return "guitars"
        case .bridge: return "arrow.triangle.swap"
        case .tone3000: return "globe"
        case .library: return "square.stack.3d.up.fill"
        case .advanced: return "wrench.and.screwdriver"
        }
    }

    var subtitle: String {
        switch self {
        case .control: return "Edit banks over Bluetooth"
        case .link: return "Both pedals, one setup"
        case .stomp: return "Control over USB MIDI"
        case .bridge: return "Control → Mac → Stomp"
        case .tone3000: return "Browse Tone3000 tones"
        case .library: return "Sounds saved in the app"
        case .advanced: return "Back up patches and settings"
        }
    }
}
