import SwiftUI

// MARK: - Footswitch model

/// What pressing a footswitch on the pedal view does.
enum PedalAction: Equatable {
    case slot(Int)
    case slots([Int])
    case scene(Int)
    case tap
    case tuner
    case looper
    case patchUp
    case patchDown
    case bankUp
    case bankDown
    case patchInBank(Int)
    case none
}

/// One footswitch of the pedal: function name, LED colour and state.
struct PedalFootswitchInfo: Identifiable {
    let id: Int
    let title: String
    let detail: String
    let color: Color
    let lit: Bool
    let flashing: Bool
    let action: PedalAction
}

/// One block of the FX chain, for the chain screen view.
struct PedalChainSlot: Identifiable {
    let id: Int
    let module: String     // short module name, for example "DRV"
    let name: String       // effect name
    let kind: PedalKind    // pedal picture, for example overdrive or chorus
    let color: Color
    let on: Bool
    let empty: Bool
}

/// Which view the pedal screen shows: the footswitch view or the FX chain view
/// (the Stomp has these two Stomp-mode views).
enum PedalScreenMode {
    case footswitch
    case chain
}

/// Footswitch LED colours from the Ampero II Stomp manual
/// ("Function/Module Color" table) and the function names of the preset
/// footswitch codes (tag 3 of the patch).
enum PedalTheme {
    static let cyan = Color(hex: 0x39D2E6)
    static let blue = Color(hex: 0x3B82F6)
    static let purple = Color(hex: 0x9B5CF6)
    static let red = Color(hex: 0xEF4444)
    static let white = Color(hex: 0xF2F2F2)
    static let green = Color(hex: 0x3FCB63)
    static let yellow = Color(hex: 0xF2C230)
    static let grey = Color(hex: 0x5B616B)

    /// LED colour per effect module: DYN/EQ cyan, FREQ/AMP blue, WAH/VOL purple,
    /// DRV/DLY red, IR/NAM white, PRE AMP/MOD green, CAB/RVB/FX/CLONE yellow.
    static func color(forModule module: String?) -> Color {
        switch (module ?? "").uppercased() {
        case "DYN", "EQ", "GLOBAL EQ": return cyan
        case "FREQ", "AMP": return blue
        case "WAH", "VOL": return purple
        case "DRV", "DLY": return red
        case "IR", "NAM": return white
        case "PRE AMP", "MOD": return green
        case "CAB", "RVB", "FX SND", "FX RTN", "FX LOOP", "CLONE": return yellow
        default: return grey
        }
    }

    /// Block outline colours of the Stomp's FX Chain View screen (Ampero II Stomp
    /// manual, "Stomp Mode (FX Chain View)"): DYN/EQ cyan, FREQ/AMP blue, WAH/VOL
    /// purple, DRV red, DLY pink, CAB amber, RVB yellow, MOD/PRE AMP green.
    static func chainColor(forModule module: String?) -> Color {
        switch (module ?? "").uppercased() {
        case "DYN", "EQ", "GLOBAL EQ": return Color(hex: 0x35B4EA)
        case "FREQ", "AMP": return Color(hex: 0x3B7CF0)
        case "WAH", "VOL": return Color(hex: 0x9B5CF6)
        case "DRV": return Color(hex: 0xEF4444)
        case "DLY": return Color(hex: 0xE8468E)
        case "CAB": return Color(hex: 0xF2A93A)
        case "RVB", "FX SND", "FX RTN", "FX LOOP", "CLONE": return Color(hex: 0xE8C43A)
        case "MOD", "PRE AMP": return Color(hex: 0x3FCB63)
        case "IR", "NAM": return Color(hex: 0xF2F2F2)
        default: return grey
        }
    }

    static func shortModule(_ module: String?) -> String {
        switch (module ?? "").uppercased() {
        case "PRE AMP": return "PRE"
        case "FX LOOP", "FX SND", "FX RTN": return "FX"
        default: return (module ?? "").uppercased()
        }
    }

    private static func slotName(_ slot: Int) -> String {
        (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
    }

    /// Footswitch 1...3 of the current patch, in pedal order.
    static func footswitches(from midi: StompMIDI) -> [PedalFootswitchInfo] {
        (0..<3).map { fs in
            let codes = midi.footswitchClick
            let code = codes.indices.contains(fs) ? codes[fs] : 0xFF
            return info(fs: fs, code: code, midi: midi)
        }
    }

    /// Step on a footswitch: send the same MIDI message to the Stomp as the real switch.
    static func press(_ action: PedalAction, midi: StompMIDI) {
        switch action {
        case .slot(let slot):
            midi.toggleSlot(slot)
        case .slots(let list):
            for slot in list { midi.toggleSlot(slot) }
        case .scene(let number):
            midi.selectScene(number - 1)
            midi.sendCC(StompCC.scene, number, label: "Scene \(number)")
        case .tap:
            midi.sendCC(StompCC.tapTempo, 127, label: "Tap tempo")
        case .tuner:
            midi.sendCC(StompCC.tuner, midi.isTunerOn ? 0 : 127, label: midi.isTunerOn ? "Tuner off" : "Tuner on")
        case .looper:
            midi.sendCC(StompCC.looperMenu, 127, label: "Looper menu")
        case .patchUp:
            midi.sendCC(StompCC.patchUp, 127, label: "Patch +")
        case .patchDown:
            midi.sendCC(StompCC.patchDown, 127, label: "Patch −")
        case .bankUp:
            midi.sendCC(StompCC.bankUp, 127, label: "Bank +")
        case .bankDown:
            midi.sendCC(StompCC.bankDown, 127, label: "Bank −")
        case .patchInBank(let number):
            // Patch 1...5 of the bank that is open: the Stomp has 3 per bank.
            guard let current = midi.currentPresetNumber else { return }
            midi.sendStompPreset(number: current / 3 * 3 + number)
        case .none:
            break
        }
    }

    /// The twelve chain slots of the current patch, for the chain screen view.
    static func chainSlots(from midi: StompMIDI) -> [PedalChainSlot] {
        (0..<12).map { slot in
            let code = midi.slotCodes.indices.contains(slot) ? midi.slotCodes[slot] : nil
            let empty = code == nil
            let effect = code.flatMap { StompEffectLibrary.effect(code: $0) }
            let module = effect?.module
            let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
            let on = midi.slotStates.indices.contains(slot) ? midi.slotStates[slot] : false
            return PedalChainSlot(id: slot,
                                  module: empty ? "" : shortModule(module),
                                  name: name,
                                  kind: PedalKind.of(module: module, group: effect?.group, name: effect?.name ?? name),
                                  color: chainColor(forModule: module),
                                  on: on && !empty,
                                  empty: empty)
        }
    }

    private static func slotDetails(_ slot: Int, in midi: StompMIDI) -> (label: String, name: String, color: Color, on: Bool, empty: Bool) {
        let empty = !(midi.slotCodes.indices.contains(slot) && midi.slotCodes[slot] != nil)
        let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "Empty") : "Empty"
        let module = midi.slotCodes.indices.contains(slot) ? midi.slotCodes[slot].flatMap { StompEffectLibrary.effect(code: $0)?.module } : nil
        let moduleText = shortModule(module)
        let label = moduleText.isEmpty ? slotName(slot) : "\(slotName(slot)) \(moduleText)"
        let on = midi.slotStates.indices.contains(slot) ? midi.slotStates[slot] : false
        return (label, empty ? "Empty slot" : name, color(forModule: module), on && !empty, empty)
    }

    private static func info(fs: Int, code: UInt8, midi: StompMIDI) -> PedalFootswitchInfo {
        switch code {
        case 0...11:
            let slot = Int(code)
            let s = slotDetails(slot, in: midi)
            return PedalFootswitchInfo(id: fs, title: s.label, detail: s.name, color: s.color,
                                       lit: s.on, flashing: false, action: s.empty ? .none : .slot(slot))
        case 12, 32...37:
            // Ctrl 1...7 (codes 12 and 32...37): switches the slots marked for
            // this footswitch in tag 8.
            let name = code == 12 ? "Ctrl 1" : "Ctrl \(Int(code) - 30)"
            let targets: [Int] = {
                guard midi.ctrlTargets.indices.contains(fs) else { return [] }
                return midi.ctrlTargets[fs].enumerated().filter { $0.element }.map { $0.offset }
            }()
            if targets.count == 1 {
                let s = slotDetails(targets[0], in: midi)
                return PedalFootswitchInfo(id: fs, title: name, detail: "\(s.label) · \(s.name)",
                                           color: s.color, lit: s.on, flashing: false,
                                           action: s.empty ? .none : .slot(targets[0]))
            }
            if targets.isEmpty {
                return PedalFootswitchInfo(id: fs, title: name, detail: "No slot set",
                                           color: grey, lit: false, flashing: false, action: .none)
            }
            let allOn = targets.allSatisfy { midi.slotStates.indices.contains($0) ? midi.slotStates[$0] : false }
            let names = targets.map { slotName($0) }.joined(separator: " + ")
            return PedalFootswitchInfo(id: fs, title: name, detail: names,
                                       color: allOn ? green : red, lit: allOn, flashing: false,
                                       action: .slots(targets))
        case 13:
            return PedalFootswitchInfo(id: fs, title: "Tap Tempo", detail: "Blue · flashes with the tempo",
                                       color: blue, lit: true, flashing: true, action: .tap)
        case 15:
            return PedalFootswitchInfo(id: fs, title: "Bank +", detail: "Next bank",
                                       color: white, lit: false, flashing: false, action: .bankUp)
        case 16:
            return PedalFootswitchInfo(id: fs, title: "Bank −", detail: "Previous bank",
                                       color: white, lit: false, flashing: false, action: .bankDown)
        case 17:
            return PedalFootswitchInfo(id: fs, title: "Looper", detail: "Opens the looper",
                                       color: yellow, lit: true, flashing: false, action: .looper)
        case 18:
            return PedalFootswitchInfo(id: fs, title: "Tuner", detail: "White · tuner on/off",
                                       color: white, lit: midi.isTunerOn, flashing: false, action: .tuner)
        case 19:
            return PedalFootswitchInfo(id: fs, title: "Bypass", detail: "No LED colour",
                                       color: grey, lit: false, flashing: false, action: .none)
        case 20:
            return PedalFootswitchInfo(id: fs, title: "Mode Change", detail: "Patch / Stomp mode",
                                       color: white, lit: false, flashing: false, action: .none)
        case 21:
            return PedalFootswitchInfo(id: fs, title: "Ctrl Temp Change", detail: "",
                                       color: white, lit: false, flashing: false, action: .none)
        case 22...26:
            let number = Int(code) - 21
            return PedalFootswitchInfo(id: fs, title: "Patch \(number)", detail: "Patch \(number) in this bank",
                                       color: white, lit: false, flashing: false, action: .patchInBank(number))
        case 27...31:
            let scene = Int(code) - 26
            return PedalFootswitchInfo(id: fs, title: "Scene \(scene)", detail: "White solid",
                                       color: white, lit: midi.currentScene == scene - 1, flashing: false,
                                       action: .scene(scene))
        case 38:
            return PedalFootswitchInfo(id: fs, title: "Patch +", detail: "Next patch",
                                       color: white, lit: false, flashing: false, action: .patchUp)
        case 39:
            return PedalFootswitchInfo(id: fs, title: "Patch −", detail: "Previous patch",
                                       color: white, lit: false, flashing: false, action: .patchDown)
        case 40:
            return PedalFootswitchInfo(id: fs, title: "Bank Select", detail: "",
                                       color: white, lit: false, flashing: false, action: .none)
        case 41:
            return PedalFootswitchInfo(id: fs, title: "EXP 1/2", detail: "Green = EXP 1 · Red = EXP 2",
                                       color: green, lit: true, flashing: false, action: .none)
        case 42:
            return PedalFootswitchInfo(id: fs, title: "Looper Rec/Play", detail: "Record, play, overdub",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 43:
            return PedalFootswitchInfo(id: fs, title: "Looper Stop", detail: "Stop / clear",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 44:
            return PedalFootswitchInfo(id: fs, title: "Looper 1/2 SPD", detail: "",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 45:
            return PedalFootswitchInfo(id: fs, title: "Looper Rev", detail: "",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 46:
            return PedalFootswitchInfo(id: fs, title: "Looper FX", detail: "",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 47:
            return PedalFootswitchInfo(id: fs, title: "Looper Undo/Redo", detail: "",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 48:
            return PedalFootswitchInfo(id: fs, title: "Drum Play/Stop", detail: "",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 49:
            return PedalFootswitchInfo(id: fs, title: "Looper Exit", detail: "",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 50:
            return PedalFootswitchInfo(id: fs, title: "Drum", detail: "Opens the drum machine",
                                       color: yellow, lit: false, flashing: false, action: .none)
        case 51:
            return PedalFootswitchInfo(id: fs, title: "Patch", detail: "",
                                       color: white, lit: false, flashing: false, action: .none)
        case 52:
            return PedalFootswitchInfo(id: fs, title: "Patch / FX Slot 1", detail: "",
                                       color: white, lit: false, flashing: false, action: .none)
        case 53:
            return PedalFootswitchInfo(id: fs, title: "Patch / Scene 2", detail: "",
                                       color: white, lit: false, flashing: false, action: .none)
        case 54:
            return PedalFootswitchInfo(id: fs, title: "Patch / Bypass", detail: "",
                                       color: white, lit: false, flashing: false, action: .none)
        default:
            return PedalFootswitchInfo(id: fs, title: "OFF", detail: "No function",
                                       color: grey, lit: false, flashing: false, action: .none)
        }
    }
}

/// Ink colour used for the print on the white pedal case.
enum PedalInk {
    static let ink = Color(hex: 0x3B3B3E)
    static let caseTop = Color(hex: 0xF4F1EA)
    static let caseBottom = Color(hex: 0xDDD9CF)
    static let screen = Color(hex: 0x0D1420)
    static let screenLine = Color(hex: 0x5FA8E8)
}

// MARK: - Pedal face (top view)

/// Top view of the Ampero II Stomp, as it looks on a pedalboard:
/// white case with the logo band, VOLUME knob (left), screen (centre),
/// MENU/VALUE knob and the green lock button (right), three quick knobs
/// under the screen, and the three glowing footswitches at the bottom.
struct PedalFaceView: View {
    let patchNumber: Int?
    let patchName: String
    let scene: Int
    let infos: [PedalFootswitchInfo]
    var chain: [PedalChainSlot] = []
    var screenMode: PedalScreenMode = .footswitch
    var onPress: ((Int) -> Void)?

    private var patchLabel: String {
        guard let number = patchNumber else { return "---" }
        return String(format: "P%02d-%d", number / 3, number % 3 + 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            logoBand
                .padding(.bottom, 12)

            // Row 1: volume knob, screen, menu knob and lock button.
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 10) {
                    PedalKnobGraphic(size: 68, angle: -55)
                    Text("VOLUME")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.3)
                        .foregroundStyle(PedalInk.ink.opacity(0.8))
                }
                .frame(width: 104)
                .padding(.top, 34)

                screenPanel

                VStack(spacing: 8) {
                    PedalKnobGraphic(size: 68, angle: 15)
                    Text("MENU / VALUE")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(PedalInk.ink.opacity(0.8))
                    Spacer(minLength: 6)
                    VStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(PedalInk.ink.opacity(0.55))
                        ZStack {
                            Circle()
                                .fill(LinearGradient(colors: [Color(hex: 0x2C3038), Color(hex: 0x14161B)], startPoint: .top, endPoint: .bottom))
                            Circle()
                                .stroke(PedalTheme.green, lineWidth: 3.5)
                            Circle()
                                .fill(Color(hex: 0x23272E))
                                .frame(width: 20, height: 20)
                        }
                        .frame(width: 34, height: 34)
                        .shadow(color: PedalTheme.green.opacity(0.85), radius: 7)
                        .help("Screen lock button on the pedal (green LED)")
                    }
                    .padding(.trailing, 6)
                }
                .frame(width: 104)
                .padding(.top, 34)
            }

            // Row 2: three quick access knobs under the screen.
            HStack(spacing: 84) {
                PedalKnobGraphic(size: 46, angle: -40)
                PedalKnobGraphic(size: 46, angle: 5)
                PedalKnobGraphic(size: 46, angle: 45)
            }
            .padding(.top, 14)

            // Row 3: footswitches with numbers and bank marks.
            HStack(alignment: .top, spacing: 0) {
                footswitchColumn(0)
                bankMark("BANK ▼")
                    .offset(y: 74)
                footswitchColumn(1)
                bankMark("BANK ▲")
                    .offset(y: 74)
                footswitchColumn(2)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 30)
        .padding(.top, 20)
        .padding(.bottom, 20)
        .frame(width: 880, height: 620, alignment: .top)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [PedalInk.caseTop, PedalInk.caseBottom],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.black.opacity(0.28), lineWidth: 1)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.65), lineWidth: 1)
                    .padding(1.5)
            }
        )
        .shadow(color: Color.black.opacity(0.55), radius: 18, y: 10)
    }

    // MARK: Case print

    private var logoBand: some View {
        HStack(alignment: .center, spacing: 12) {
            // Round Hotone mark.
            ZStack {
                Circle().stroke(PedalInk.ink.opacity(0.85), lineWidth: 1.5)
                VStack(spacing: 2.5) {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(PedalInk.ink.opacity(0.75)).frame(width: 11, height: 1.4)
                    }
                }
                .rotationEffect(.degrees(-28))
            }
            .frame(width: 26, height: 26)
            Text("AMPERO")
                .font(.system(size: 22, weight: .light))
                .tracking(3.6)
                .foregroundStyle(PedalInk.ink.opacity(0.9))
            Text("III")
                .font(.system(size: 17, weight: .bold))
                .italic()
                .foregroundStyle(PedalInk.ink.opacity(0.85))
            Text("STOMP")
                .font(.system(size: 16, weight: .heavy))
                .tracking(2.4)
                .foregroundStyle(PedalInk.ink.opacity(0.9))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(PedalInk.ink.opacity(0.85), lineWidth: 1.6))
            Rectangle().fill(PedalInk.ink.opacity(0.5)).frame(width: 1, height: 30).padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 3) {
                Text("CDCM HD Gen 2")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.4)
                Text("Amp Modeler / Effects Processor")
                    .font(.system(size: 10, weight: .regular))
            }
            .foregroundStyle(PedalInk.ink.opacity(0.78))
            Spacer(minLength: 0)
            Text("HOTONE")
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .tracking(0.6)
                .italic()
                .foregroundStyle(PedalInk.ink.opacity(0.9))
        }
    }

    // MARK: Screen

    private var screenPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            screenHeader
            Group {
                if screenMode == .chain {
                    chainScreen
                } else {
                    footswitchScreen
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            screenFooter
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: 252)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x101826), Color(hex: 0x0A101A)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color(hex: 0x1B1D21), lineWidth: 7).padding(-3))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.45), radius: 6, y: 3)
    }

    private var screenHeader: some View {
        HStack(spacing: 7) {
            // Orange P mark.
            Text("P")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundStyle(Color(hex: 0xFF7A1A))
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color(hex: 0xFF7A1A), lineWidth: 2))
            Text(patchLabel)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(hex: 0xDCE8F5))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color(hex: 0x3E7FC4), lineWidth: 1.2))
            Text(patchName.isEmpty ? "No patch name" : patchName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(hex: 0xEAF2FB).opacity(patchName.isEmpty ? 0.45 : 0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Spacer(minLength: 4)
            Text("SCENE \(scene + 1)")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(hex: 0xEAF2FB).opacity(0.9))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color(hex: 0x3E7FC4).opacity(0.35)))
        }
    }

    private var footswitchScreen: some View {
        HStack(spacing: 8) {
            ForEach(Array(infos.enumerated()), id: \.element.id) { index, info in
                footswitchTile(index: index, info: info)
            }
        }
    }

    private func footswitchTile(index: Int, info: PedalFootswitchInfo) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Text("FS \(index + 1)")
                    .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                    .opacity(0.8)
                Spacer(minLength: 0)
                if info.lit {
                    Circle()
                        .fill(info.flashing ? Color.white.opacity(0.95) : Color.black.opacity(0.6))
                        .frame(width: 5, height: 5)
                }
            }
            Spacer(minLength: 0)
            Text(info.title)
                .font(.system(size: 13, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(info.detail)
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .opacity(0.9)
        }
        .foregroundStyle(info.lit ? Color.black.opacity(0.9) : Color(hex: 0xEAF2FB).opacity(0.92))
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(info.lit ? info.color.opacity(info.flashing ? 0.85 : 0.92) : Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(info.lit ? Color.clear : info.color.opacity(0.7), lineWidth: 1.2)
        )
    }

    // FX chain screen, like the Stomp shows it: chain A (top) and chain B (bottom).
    private var chainScreen: some View {
        HStack(spacing: 6) {
            chainNode("IN")
            VStack(spacing: 12) {
                chainRow(0..<6)
                chainRow(6..<12)
            }
            chainNode("OUT")
        }
    }

    private func chainNode(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color(hex: 0xDCE9F6))
            .frame(width: 30, height: 28)
            .overlay(HexagonShape().stroke(Color(hex: 0x6FA8DC), lineWidth: 1.2))
    }

    private func chainRow(_ range: Range<Int>) -> some View {
        HStack(spacing: 9) {
            ForEach(Array(range), id: \.self) { slot in
                chainBlock(slot)
            }
        }
    }

    // Block like the Stomp's FX Chain View screen: dark tile, coloured outline,
    // module tab top-left, white module icon. Colour and icon show ON/OFF.
    private func chainBlock(_ slot: Int) -> some View {
        let item: PedalChainSlot = chain.indices.contains(slot) ? chain[slot] : PedalChainSlot(id: slot, module: "", name: "", kind: .pedal, color: PedalTheme.grey, on: false, empty: true)
        return FxChainTile(module: item.module, kind: item.kind, color: item.color, on: item.on, empty: item.empty, tile: 62)
            .frame(maxWidth: .infinity)
            .help(item.empty ? "Empty slot" : "\(item.name) · \(item.on ? "ON" : "OFF")")
    }

    private var screenFooter: some View {
        HStack(spacing: 6) {
            Text(screenMode == .chain ? "FX CHAIN VIEW" : "FOOTSWITCH VIEW")
                .font(.system(size: 8, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Color(hex: 0xBFD4EA).opacity(0.55))
            Spacer(minLength: 0)
            ForEach(["PATCH", "EDIT", "SAVE"], id: \.self) { label in
                Text(label)
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xEAF2FB).opacity(0.7))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.08)))
            }
        }
    }

    // MARK: Footswitches

    private func footswitchColumn(_ index: Int) -> some View {
        let info: PedalFootswitchInfo = infos.indices.contains(index) ? infos[index] : PedalFootswitchInfo(id: index, title: "OFF", detail: "", color: PedalTheme.grey, lit: false, flashing: false, action: .none)
        return PedalFootswitchGraphic(index: index, info: info, onPress: onPress)
            .frame(maxWidth: .infinity)
    }

    private func bankMark(_ text: String) -> some View {
        VStack(spacing: 4) {
            Text(text)
                .font(.system(size: 11, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(PedalInk.ink.opacity(0.78))
            Rectangle()
                .fill(PedalInk.ink.opacity(0.32))
                .frame(width: 128, height: 1.2)
        }
        .frame(width: 140)
    }
}

/// Black knob with a pointer line, as on the pedal.
struct PedalKnobGraphic: View {
    var size: CGFloat = 50
    var angle: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.36), Color(white: 0.12), Color(white: 0.06)],
                                     center: UnitPoint(x: 0.36, y: 0.28),
                                     startRadius: 2, endRadius: size * 0.66))
            Circle().stroke(Color.white.opacity(0.18), lineWidth: 1)
            Capsule()
                .fill(Color.white.opacity(0.85))
                .frame(width: max(2, size * 0.045), height: size * 0.30)
                .offset(y: -size * 0.17)
                .rotationEffect(.degrees(angle))
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.28), radius: 3, y: 2)
    }
}

/// One footswitch of the pedal: number above, glowing LED ring around a metal
/// button, function name below. Lit = it shines in its function colour.
struct PedalFootswitchGraphic: View {
    let index: Int
    let info: PedalFootswitchInfo
    var onPress: ((Int) -> Void)?

    var body: some View {
        VStack(spacing: 2) {
            Text("\(index + 1)")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(PedalInk.ink.opacity(0.8))
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !info.flashing)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let pulse = info.flashing ? 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 2 * .pi * 1.5)) : 1.0
                ZStack {
                    // Clear lens base around the button.
                    Circle()
                        .fill(RadialGradient(colors: [Color(white: 0.86), Color(white: 0.68), Color(white: 0.60)],
                                             center: .init(x: 0.4, y: 0.3), startRadius: 24, endRadius: 60))
                        .frame(width: 116, height: 116)
                        .overlay(Circle().stroke(Color.black.opacity(0.3), lineWidth: 1))
                    // LED ring: its colour when on, clear white when off.
                    Circle()
                        .stroke(info.lit ? info.color.opacity(pulse) : Color(white: 0.93).opacity(0.95), lineWidth: 10)
                        .frame(width: 104, height: 104)
                        .shadow(color: info.lit ? info.color.opacity(0.95 * pulse) : Color.clear, radius: info.lit ? 12 : 0)
                    // Metal button with the lens in the centre.
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: info.lit
                                                 ? [Color.white.opacity(0.80), info.color.opacity(0.95), info.color.opacity(0.72)]
                                                 : [Color(white: 0.88), Color(white: 0.66), Color(white: 0.58)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                        Circle().stroke(Color.black.opacity(0.45), lineWidth: 1.4)
                        Circle().stroke(Color.white.opacity(info.lit ? 0.65 : 0.45), lineWidth: 1).padding(4)
                        Circle()
                            .fill(info.lit ? Color.white.opacity(0.22) : Color(white: 0.78))
                            .frame(width: 38, height: 38)
                            .overlay(Circle().stroke(Color.black.opacity(0.28), lineWidth: 1))
                        Circle()
                            .fill(Color.white.opacity(info.lit ? 0.20 : 0.35))
                            .frame(width: 14, height: 14)
                            .offset(x: -8, y: -8)
                            .blur(radius: 2)
                    }
                    .frame(width: 76, height: 76)
                    .shadow(color: info.lit ? info.color.opacity(0.75 * pulse) : Color.black.opacity(0.22), radius: info.lit ? 10 : 3, y: 3)
                }
                .frame(width: 120, height: 120)
            }
            Text(info.title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PedalInk.ink.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: 13)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onPress?(index)
        }
        .help("Step on footswitch \(index + 1): \(info.title)\(info.detail.isEmpty ? "" : " · " + info.detail)")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Footswitch \(index + 1), \(info.title)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Pedal window (sheet)

/// Window that shows the pedal from above and lets you step on the footswitches.
struct PedalWindowView: View {
    @EnvironmentObject var midi: StompMIDI
    @Environment(\.dismiss) private var dismiss
    @State private var screenMode: PedalScreenMode = .footswitch

    private var infos: [PedalFootswitchInfo] { PedalTheme.footswitches(from: midi) }
    private var chain: [PedalChainSlot] { PedalTheme.chainSlots(from: midi) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("STOMP PEDAL · TOP VIEW")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Palette.muted)
                Spacer(minLength: 8)
                Text("Screen")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Button("Footswitch view") { screenMode = .footswitch }
                    .buttonStyle(PillButtonStyle(color: Palette.violet, filled: screenMode == .footswitch, compact: true))
                Button("FX chain view") { screenMode = .chain }
                    .buttonStyle(PillButtonStyle(color: Palette.violet, filled: screenMode == .chain, compact: true))
                Divider().frame(height: 16).overlay(Palette.stroke)
                Button("Close") { dismiss() }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Palette.sidebar)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.stroke).frame(height: 1) }

            ScrollView {
                VStack(spacing: 12) {
                    PedalFaceView(patchNumber: midi.currentPresetNumber,
                                  patchName: midi.currentPresetName,
                                  scene: midi.currentScene,
                                  infos: infos,
                                  chain: chain,
                                  screenMode: screenMode,
                                  onPress: press)
                    if midi.currentPresetName.isEmpty {
                        Text("No patch data yet. The Stomp did not send the patch. Press “Read name” on the Stomp page.")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.accent)
                    }
                    Text("Look down view of the Stomp: white case, screen, knobs, and the three footswitches. The screen shows either the footswitch view (what each footswitch does) or the FX chain view, like the two Stomp-mode screen views. A lit footswitch shines in the colour that the Hotone manual gives to its function or effect module (for example red for DRV/DLY, green for MOD/PRE AMP, yellow for CAB/RVB, white for scenes); off = clear ring. Click a footswitch to step on it: it sends the same MIDI control to the Stomp as the real switch.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(22)
            }
        }
        .frame(width: 940, height: 790)
        .background(Palette.background)
    }

    private func press(_ fs: Int) {
        guard infos.indices.contains(fs) else { return }
        PedalTheme.press(infos[fs].action, midi: midi)
    }
}

// MARK: - Right-click menu of a Stomp footswitch

/// Right-click menu of a Stomp footswitch (FS 1...3): pick what the switch
/// does in the open patch. It is used on the Stomp page tiles and on the
/// Link Pedals map rows. The pick goes to the edit buffer at once (preview);
/// Save patch stores it on the Stomp.
struct StompFSMenu: View {
    @ObservedObject var midi: StompMIDI
    let fs: Int

    /// The slot name of a chain position: A1...A6, then B1...B6.
    private static func fsSlotTitle(_ slot: Int) -> String {
        (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
    }

    /// The single functions the menu offers, with the Hotone function codes
    /// (kFSMapFunc, FORMAT.md 6.5). Each one works on a left click of the
    /// switch (PedalTheme.press).
    private static let functions: [(code: UInt8, title: String)] = [
        (13, "Tap tempo"),
        (18, "Tuner"),
        (17, "Looper"),
        (15, "Bank +"),
        (16, "Bank −"),
        (38, "Patch +"),
        (39, "Patch −")
    ]

    /// Effect slots use codes 0...11, Scene 1...3 use 26 + scene (27...29).
    /// Scene 4/5 (30/31) is left out: the Stomp has 3 scenes, and edits in
    /// scene 4/5 stop its firmware.
    var body: some View {
        let current = midi.footswitchClick.indices.contains(fs) ? midi.footswitchClick[fs] : 0xFF
        Text(current == 0xFF ? "FS \(fs + 1) · off" : "FS \(fs + 1) · pick what it does")
        Divider()
        Menu("Effect slot on/off") {
            ForEach(0..<12, id: \.self) { slot in
                let empty = !(midi.slotCodes.indices.contains(slot) && midi.slotCodes[slot] != nil)
                let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
                let label = Self.fsSlotTitle(slot)
                let title = "\(label) · \(empty ? "Empty" : (name.isEmpty ? "Effect" : name))"
                Button {
                    choose(code: UInt8(slot), name: "\(title) on/off")
                } label: {
                    Text(current == UInt8(slot) ? "\(title) ✓" : title)
                }
            }
        }
        Divider()
        ForEach(Self.functions, id: \.code) { item in
            Button {
                choose(code: item.code, name: item.title)
            } label: {
                Text(current == item.code ? "\(item.title) ✓" : item.title)
            }
        }
        Menu("Scene") {
            ForEach(1...3, id: \.self) { scene in
                let code = UInt8(26 + scene)
                Button {
                    choose(code: code, name: "Scene \(scene)")
                } label: {
                    Text(current == code ? "Scene \(scene) ✓" : "Scene \(scene)")
                }
            }
        }
        Button {
            choose(code: 12, name: "Ctrl 1")
        } label: {
            Text(current == 12 ? "Ctrl 1 (switch the slots marked for this switch) ✓" : "Ctrl 1 (switch the slots marked for this switch)")
        }
        Divider()
        Button {
            choose(code: 0xFF, name: "Off")
        } label: {
            Text(current == 0xFF ? "Off (no function) ✓" : "Off (no function)")
        }
        Divider()
        Text("Goes to the edit buffer at once. Save patch stores it on the Stomp.")
    }

    /// Give the Stomp footswitch the function with Hotone code `code`.
    private func choose(code: UInt8, name: String) {
        _ = midi.setFootswitchClick(fs, to: code, name: name)
    }
}
