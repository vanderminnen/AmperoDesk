import Foundation

/// One global setting of the Ampero II Stomp. Every setting is a parameter
/// address 0xGGGG00nn. `get 0xGGGG0000` reads the whole group: parameter n is
/// at byte n-1 of the answer (a few groups have their own layout, see getByte).
/// Setting one parameter = set command with the address as cmd and the value
/// as payload. The Stomp does not answer set commands.
/// Source: Hotone editor global settings (tools/FORMAT.md 6.5, js/globals.js).
struct GlobalParam: Identifiable {
    enum Kind {
        /// Index = value (Input Mode, Output Source, ...).
        case options([String])
        /// Explicit value / label pairs (the value is not the list index).
        case choices([(value: Int, label: String)])
        /// dB level, -61 (the low end) = Mute.
        case level(ClosedRange<Int>)
        case range(ClosedRange<Int>, String)
        case colors([String])
        case onOff
        /// Footswitch function code.
        case fsFunction
    }

    let addr: UInt32
    let name: String
    let kind: Kind
    /// Byte in the group's get answer (default: low byte of the address - 1).
    var getByte: Int? = nil
    /// Value offset in the get answer (PATCH FS FUNC: 0x33 + option).
    var base: Int = 0
    var u32: Bool = false
    var u16: Bool = false
    /// Shown only when EXP/CTRL Function has this value (1 Single FS, 2 Dual FS).
    var mode: Int? = nil
    /// Set payload when it is not a plain 1/2/4 byte value.
    var encode: (([Int]) -> [UInt8])? = nil

    /// Unique row id: one address is used twice (EXT FS1 in Dual FS and EXT FS2).
    var id: String { "\(addr)-\(mode ?? 0)-\(name)" }
    var group: UInt32 { addr & 0xFFFF0000 }
    var byteIndex: Int { getByte ?? (Int(addr & 0xFFFF) - 1) }
    var isLevel: Bool {
        if case .level = kind { return true }
        return false
    }

    /// Picker entries as (value, label). Empty for kinds that are not a picker.
    var choices: [(value: Int, label: String)] {
        switch kind {
        case .options(let options): return options.enumerated().map { (value: $0.offset, label: $0.element) }
        case .choices(let choices): return choices
        default: return []
        }
    }

    /// Channels 1...16 (0...15) and Omni (16), as picker labels.
    static let channelOptions = (0..<16).map { "Channel \($0 + 1)" } + ["Omni"]

    /// Value of this setting from the answer of its group's get command.
    func value(in answer: [UInt8]) -> Int? {
        let i = byteIndex
        guard i >= 0, i < answer.count else { return nil }
        let b = Int(answer[i])
        if u16 {
            guard i + 1 < answer.count else { return nil }
            return b | (Int(answer[i + 1]) << 8)
        }
        if isLevel { return Int(Int8(bitPattern: UInt8(b))) }
        return b - base
    }

    /// Set command payload for a value.
    func payload(_ value: Int) -> [UInt8] {
        if let encode { return encode([value]) }
        if u32 {
            let v = UInt32((base + value) & 0xFFFFFFFF)
            return (0..<4).map { UInt8((v >> UInt32($0 * 8)) & 0xFF) }
        }
        if u16 { return [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)] }
        return [UInt8((value + base) & 0xFF)]
    }

    /// Text for a value, like the Hotone editor shows it.
    func describe(_ value: Int) -> String {
        switch kind {
        case .onOff: return value == 0 ? "Off" : "On"
        case .level(let range): return value <= range.lowerBound ? "Mute" : "\(value) dB"
        case .range(_, let unit): return "\(value)\(unit)"
        case .colors: return value >= 0 && value < 7 ? "Color \(value + 1)" : "Color \(value)"
        case .options(let options):
            if value >= 0, value < options.count { return options[value] }
            return "value \(value)"
        case .choices(let choices):
            return choices.first { $0.value == value }?.label ?? "value \(value)"
        case .fsFunction: return GlobalFS.name(value)
        }
    }
}

/// A group of global settings, read with one get command.
struct GlobalGroup: Identifiable {
    let id: String
    let title: String
    let icon: String
    let get: UInt32
    let params: [GlobalParam]
    var note: String? = nil
}

enum GlobalFS {
    /// Footswitch function codes (HTBaseDefine.kFSMapFunc).
    static let labels: [Int: String] = {
        var map: [Int: String] = [0xFF: "Off", 12: "Ctrl 1", 13: "Tap Tempo", 15: "Bank +", 16: "Bank −",
                                  17: "Looper", 18: "Tuner", 19: "Bypass", 20: "Mode Change", 21: "Ctrl Temp Change",
                                  38: "Patch +", 39: "Patch −", 40: "Bank Select", 41: "EXP 1/2",
                                  42: "Looper Rec/Play", 43: "Looper Stop", 44: "Looper 1/2 SPD", 45: "Looper Rev",
                                  46: "Loop FX", 47: "Looper Undo/Redo", 48: "Drum Play/Stop", 49: "Looper Exit",
                                  50: "Drum", 51: "Patch", 52: "Patch/FX Slot 1", 53: "Patch/Scene 2", 54: "Patch/Bypass"]
        let slots = ["A1", "A2", "A3", "A4", "A5", "A6", "B1", "B2", "B3", "B4", "B5", "B6"]
        for (i, slot) in slots.enumerated() { map[i] = "\(slot) On/Off" }
        for n in 1...5 { map[21 + n] = "Patch \(n)"; map[26 + n] = "Scene \(n)" }
        for n in 2...7 { map[30 + n] = "Ctrl \(n)" }
        return map
    }()

    static func name(_ code: Int) -> String {
        labels[code] ?? "function \(code)"
    }

    /// Functions the Stomp editor offers for an external footswitch
    /// (kFSTapList). Scene 4/5 are left out: they stop the Stomp firmware.
    static let choices: [Int] = [42, 43, 47, 44, 45, 17, 49, 18, 50, 48, 15, 16, 13, 38, 39,
                                 27, 28, 29, 41, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
}

/// Global EQ (group 0x0003). get 0x00030000 answers with f32[37]:
/// [0] EQ on/off, [1...36] values (index 0...35), [30] is the EQ volume.
/// Set: 0x00030001 u32 on/off, 0x00030002 u32 index + f32 value, 0x00030004 u32 0 = reset.
enum GlobalEQ {
    struct Band: Identifiable {
        let name: String
        let on: Int
        let freq: Int
        let q: Int
        let gain: Int?
        var id: String { name }
    }

    static let get: UInt32 = 0x00030000
    static let switchCmd: UInt32 = 0x00030001
    static let valueCmd: UInt32 = 0x00030002
    static let resetCmd: UInt32 = 0x00030004
    static let valueCount = 36
    static let volume = 30

    /// Short name of a Global EQ value (30 = Volume).
    static func valueName(_ index: Int) -> String {
        if index == volume { return "Volume" }
        for band in bands {
            let parts: [(Int?, String)] = [(band.on, "on"), (band.freq, "freq"), (band.q, "Q"), (band.gain, "gain")]
            if let part = parts.first(where: { $0.0 == index }) { return "\(band.name) \(part.1)" }
        }
        return "value \(index)"
    }

    static let bands: [Band] = [
        Band(name: "Low Cut", on: 0, freq: 1, q: 2, gain: nil),
        Band(name: "Low Shelf", on: 3, freq: 4, q: 5, gain: 6),
        Band(name: "Band 1", on: 7, freq: 8, q: 9, gain: 10),
        Band(name: "Band 2", on: 11, freq: 12, q: 13, gain: 14),
        Band(name: "Band 3", on: 15, freq: 16, q: 17, gain: 18),
        Band(name: "Band 4", on: 19, freq: 20, q: 21, gain: 22),
        Band(name: "High Shelf", on: 23, freq: 24, q: 25, gain: 26),
        Band(name: "High Cut", on: 27, freq: 28, q: 29, gain: nil)
    ]
}

enum GlobalSettings {
    static let groups: [GlobalGroup] = [
        GlobalGroup(id: "io", title: "Input / Output", icon: "cable.connector", get: 0x00010000, params: [
            GlobalParam(addr: 0x00010001, name: "Input Mode (L)", kind: .options(["Electric Guitar", "Acoustic Guitar", "Line"])),
            GlobalParam(addr: 0x00010002, name: "Input Mode (R)", kind: .options(["Electric Guitar", "Acoustic Guitar", "Line"])),
            GlobalParam(addr: 0x0001000e, name: "Output Level", kind: .options(["Instrument", "Line"])),
            GlobalParam(addr: 0x00010009, name: "Bypass Mode", kind: .options(["True Bypass", "DSP Bypass"])),
            GlobalParam(addr: 0x0001000f, name: "Output Source", kind: .options(["Normal", "USB Only", "Dry"])),
            GlobalParam(addr: 0x00010008, name: "FX Send Source", kind: .options(["Normal", "USB Only", "Dry"])),
            GlobalParam(addr: 0x00010010, name: "No Cab Mode (L)", kind: .options(["OFF", "CAB Only", "IR Only", "CAB+IR"])),
            GlobalParam(addr: 0x00010011, name: "No Cab Mode (R)", kind: .options(["OFF", "CAB Only", "IR Only", "CAB+IR"]))
        ]),
        GlobalGroup(id: "usb", title: "USB Audio", icon: "waveform", get: 0x00020000, params: [
            GlobalParam(addr: 0x00020001, name: "Rec Level (1/2)", kind: .level(-61...20)),
            GlobalParam(addr: 0x00020002, name: "Rec Level (3/4)", kind: .level(-61...20)),
            GlobalParam(addr: 0x00020003, name: "Rec Level (5/6)", kind: .level(-61...20)),
            GlobalParam(addr: 0x00020004, name: "Rec Level (7/8)", kind: .level(-61...20)),
            GlobalParam(addr: 0x00020005, name: "Monitor Level", kind: .level(-61...6)),
            GlobalParam(addr: 0x00020009, name: "Output Source", kind: .options(["USB Out OFF", "USB Out 1/2", "USB Out 3/4", "USB Out 5/6", "USB Out 7/8"])),
            GlobalParam(addr: 0x00020007, name: "FX Send Source", kind: .options(["USB Out OFF", "USB Out 1/2", "USB Out 3/4", "USB Out 5/6", "USB Out 7/8"]))
        ]),
        GlobalGroup(id: "controls", title: "Controls", icon: "hand.tap", get: 0x00070000, params: [
            GlobalParam(addr: 0x00070005, name: "PATCH FS FUNC", kind: .options(["Patch", "Patch/FX Slot 1", "Patch/Scene 2", "Patch/Bypass"]),
                        getByte: 7, base: 0x33, u32: true),
            GlobalParam(addr: 0x00080004, name: "Bank Select Mode", kind: .options(["Initial", "Wait"])),
            GlobalParam(addr: 0x00080001, name: "Auto Cab Match", kind: .onOff),
            GlobalParam(addr: 0x00070001, name: "EXP/CTRL Function", kind: .options(["EXP 1/2", "Single FS", "Dual FS"]),
                        getByte: 0, encode: { v in [0, 0, UInt8(v[0] & 0xFF), 0] }),
            GlobalParam(addr: 0x00070002, name: "EXT FS1", kind: .fsFunction, mode: 1,
                        encode: { v in [0, 0, UInt8(v[0] & 0xFF), 0] }),
            GlobalParam(addr: 0x00070003, name: "EXT FS1", kind: .fsFunction, mode: 2,
                        encode: { v in [0, 0, UInt8(v[0] & 0xFF), 0] }),
            GlobalParam(addr: 0x00070003, name: "EXT FS2", kind: .fsFunction, getByte: 3, mode: 2,
                        encode: { v in [1, 0, UInt8(v[0] & 0xFF), 0] }),
            GlobalParam(addr: 0x00070006, name: "Global Tempo", kind: .onOff)
        ], note: "EXT FS1 and EXT FS2 follow the EXP/CTRL Function. The Bank Select Mode and Auto Cab Match read from the Device Display group."),
        GlobalGroup(id: "midi", title: "MIDI", icon: "music.note", get: 0x00060000, params: [
            // Tested on the Stomp (V2.5.0): the pedal reports and takes the
            // values 1, 2, 3 (not the 0, 1, 2 of the Hotone editor list).
            // Mixed = 3 (factory default, USB stays alive), USB Only = 2
            // (written and read back: 2, USB stays alive). DIN Only = 1 by
            // elimination; it was not written because USB goes silent then.
            GlobalParam(addr: 0x00060001, name: "MIDI In Source", kind: .choices([(value: 1, label: "DIN Only"), (value: 2, label: "USB Only"), (value: 3, label: "Mixed")])),
            GlobalParam(addr: 0x00060002, name: "Input Channel (DIN)", kind: .options(GlobalParam.channelOptions)),
            GlobalParam(addr: 0x00060003, name: "Input Channel (USB)", kind: .options(GlobalParam.channelOptions)),
            GlobalParam(addr: 0x00060008, name: "Clock Source", kind: .options(["Internal", "DIN Only", "USB Only", "External", "Mixed"])),
            GlobalParam(addr: 0x00060006, name: "Clock Out (DIN)", kind: .onOff),
            GlobalParam(addr: 0x00060007, name: "Clock Out (USB)", kind: .onOff)
        ], note: "MIDI In Source values on the Stomp: 3 = Mixed, 2 = USB Only, 1 = DIN Only. DIN Only stops MIDI over USB, so the app cannot change it back: pick USB Only or Mixed on the Stomp screen (GLOBAL → MIDI)."),
        GlobalGroup(id: "drum", title: "Drum / Metronome", icon: "metronome", get: 0x000a0000, params: [
            GlobalParam(addr: 0x000a0005, name: "Play", kind: .onOff, getByte: 5),
            GlobalParam(addr: 0x000a0004, name: "Rhythm", kind: .options(StompDrumRhythm.all.map { "\($0.id). \($0.name)" }), getByte: 4),
            GlobalParam(addr: 0x000a0003, name: "BPM", kind: .range(40...300, " BPM"), getByte: 2, u16: true),
            GlobalParam(addr: 0x000a0002, name: "Volume", kind: .range(0...100, "")),
            GlobalParam(addr: 0x000a0001, name: "Drum Sync", kind: .onOff)
        ], note: "Drum Sync: the drum machine follows the tempo of the current patch."),
        GlobalGroup(id: "display", title: "Device Display", icon: "rectangle.on.rectangle", get: 0x00080000, params: [
            GlobalParam(addr: 0x00080002, name: "Patch Mode", kind: .options(["Mode 1", "Mode 2"])),
            GlobalParam(addr: 0x0008000d, name: "Stomp Mode", kind: .options(["Footswitch", "Effect Chain"])),
            GlobalParam(addr: 0x00080006, name: "Color", kind: .colors(["#f5b041", "#ff4d4d", "#4d7cff", "#a05cff", "#4dd2ff", "#7dff4d", "#ff9a3d"])),
            GlobalParam(addr: 0x00080007, name: "Display Time", kind: .options(["Always On", "1 Min", "5 Min", "10 Min", "20 Min", "30 Min", "40 Min", "50 Min", "60 Min"]))
        ])
    ]

    /// The EXP/CTRL Function, which decides the EXT FS rows.
    static let ctrlMode: GlobalParam = groups.first { $0.id == "controls" }!.params.first { $0.addr == 0x00070001 }!
}

/// Values and read state of the global settings of the Ampero II Stomp.
/// Its own observable object: the big Ampero II Stomp page does not watch it,
/// so a global answer or a read step does not redraw that page.
final class GlobalSettingsStore: ObservableObject {
    /// Answer bytes of each global group that was read (key = group get command).
    @Published var answers: [UInt32: [UInt8]] = [:]
    /// Global EQ answer: 37 floats, [0] = on/off, [1...36] = values.
    @Published var eqFloats: [Float] = []
    /// The Stomp is answering a read now.
    @Published private(set) var reading = false
    /// True after one full read was asked for (single answers may still be missing).
    @Published private(set) var known = false
    /// One line for the user: reading, done, or what was not answered.
    @Published var status = ""
    /// True when the last read finished without missing answers.
    @Published private(set) var statusOK = false

    var eqKnown: Bool { !eqFloats.isEmpty }

    func beginRead() {
        reading = true
        statusOK = false
        status = "Reading global settings…"
    }

    func finishRead(failed: [UInt32]) {
        reading = false
        known = true
        statusOK = failed.isEmpty
        if failed.isEmpty {
            status = "Global settings read from the Stomp."
        } else {
            let names = failed.map { String(format: "0x%08X", $0) }.joined(separator: ", ")
            status = "Read done, but no answer for: \(names)."
        }
    }

    /// Keep the answer of a group, or of the Global EQ (f32 values).
    func store(_ cmd: UInt32, _ data: [UInt8]) {
        guard cmd == GlobalEQ.get else {
            answers[cmd] = data
            return
        }
        var floats: [Float] = []
        for b in stride(from: 0, to: data.count - 3, by: 4) {
            let bits = UInt32(data[b]) | (UInt32(data[b + 1]) << 8) | (UInt32(data[b + 2]) << 16) | (UInt32(data[b + 3]) << 24)
            floats.append(Float(bitPattern: bits))
        }
        if !floats.isEmpty { eqFloats = floats }
    }

    /// Value of a global setting as last read or set. nil = not read yet.
    func value(_ param: GlobalParam) -> Int? {
        guard let answer = answers[param.group] else { return nil }
        return param.value(in: answer)
    }

    /// Put a value we sent into our copy of its group (the Stomp does not answer sets).
    func storeValue(_ param: GlobalParam, _ value: Int) {
        let index = param.byteIndex
        var answer = answers[param.group] ?? []
        if answer.count <= index {
            answer.append(contentsOf: [UInt8](repeating: 0, count: index + 1 - answer.count))
        }
        answer[index] = UInt8((value + param.base) & 0xFF)
        if param.u16 {
            if answer.count <= index + 1 { answer.append(0) }
            answer[index + 1] = UInt8((value >> 8) & 0xFF)
        }
        answers[param.group] = answer
    }

    // Global EQ helpers

    func eqOn() -> Bool { (eqFloats.first ?? 0) >= 0.5 }

    /// EQ value at the Global EQ index (0...35, 30 = volume).
    func eqValue(_ index: Int) -> Float {
        let i = index + 1
        return eqFloats.indices.contains(i) ? eqFloats[i] : 0
    }

    func setEqOn(_ on: Bool) {
        if !eqFloats.isEmpty { eqFloats[0] = on ? 1 : 0 }
    }

    func setEqValue(_ index: Int, _ value: Float) {
        if eqFloats.indices.contains(index + 1) { eqFloats[index + 1] = value }
    }
}
