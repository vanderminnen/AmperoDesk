import SwiftUI

/// Hidden "MIDI Signal Lab": a left-side drawer that lists every MIDI signal
/// the app knows for the Ampero II Stomp (from Hotone's MIDI Control
/// Information List, firmware V2.0.0) and sends them from switches, sliders
/// and a raw byte box. Opened from the Advanced page only.
struct SignalLabView: View {
    @EnvironmentObject var midi: StompMIDI
    @EnvironmentObject var control: AmperoControlBLE
    var onClose: () -> Void

    @State private var tab = 0            // 0 = Stomp, 1 = Control, 2 = Raw
    @State private var channel = 1        // shown on the Stomp tab, 1...16
    @State private var isOn: [String: Bool] = [:]
    @State private var values: [String: Double] = [:]
    @State private var tempoDraft: Double = 120
    @State private var patchDraft: Double = 1
    @State private var rawHex = ""
    @State private var rawMessage = ""

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider().overlay(Palette.stroke)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch tab {
                        case 0: stompTab
                        case 1: controlTab
                        default: rawTab
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
                Divider().overlay(Palette.stroke)
                logBar
            }
            .frame(width: 620)
            .frame(maxHeight: .infinity)
            .background(Palette.sidebar)
            .overlay(alignment: .trailing) {
                Rectangle().fill(Palette.stroke).frame(width: 1)
            }
            .shadow(color: .black.opacity(0.55), radius: 18, x: 6, y: 0)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - Header and tabs

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "flask.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("MIDI SIGNAL LAB")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(Palette.text)
                    Text("Every signal the app knows, sent by hand. No prompt: what you press is sent at once.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Button { onClose() } label: { Label("Close", systemImage: "xmark") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    .keyboardShortcut(.escape, modifiers: [])
            }
            HStack(spacing: 2) {
                tabButton("Ampero II Stomp", 0, icon: "guitars")
                tabButton("Ampero Control", 1, icon: "slider.horizontal.3")
                tabButton("Raw bytes", 2, icon: "terminal")
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.panel))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
        }
        .padding(.horizontal, 16)
        .padding(.top, 42)
        .padding(.bottom, 10)
    }

    private func tabButton(_ title: String, _ value: Int, icon: String) -> some View {
        Button { tab = value } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(tab == value ? Palette.background : Palette.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tab == value ? Palette.accent : Color.clear))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Stomp tab

    private var stompTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.35))
                Text(midi.isOutputConnected ? "Stomp output connected. The Stomp listens on channel 1; all rows below send on channel 1." : "No Stomp output. Pick a MIDI output on the Ampero II Stomp page first.")
                    .font(.system(size: 10))
                    .foregroundStyle(midi.isOutputConnected ? Palette.text : Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            section("PATCH AND TEMPO") {
                sliderRow("Patch volume", "CC 7", key: "vol", range: 0...127, unit: "")
                sliderRow("Expression", "CC 11", key: "exp", range: 0...127, unit: "")
                sliderRow("Tempo", "CC 74 + CC 75", key: "tempo", range: 40...300, unit: " BPM", sendOnRelease: true, defaultSend: true)
                HStack(spacing: 8) {
                    Text("Patch")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .frame(width: 150, alignment: .leading)
                    Text("CC 0 + PC")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 96, alignment: .leading)
                    Slider(value: $patchDraft, in: 1...300, step: 1)
                        .controlSize(.small)
                    Text(patchText(Int(patchDraft)))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 52, alignment: .trailing)
                    Button("Load") { midi.sendStompPreset(number: Int(patchDraft)) }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                }
            }

            section("FX CHAIN · OFF / ON") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 4) {
                    ForEach(0..<12, id: \.self) { i in
                        toggleRow(slotName(i), "CC \(48 + i)", key: "slot\(i)", cc: 48 + i)
                    }
                    ForEach(0..<3, id: \.self) { i in
                        toggleRow("FS \(i + 1) slot", "CC \(79 + i)", key: "fs\(i)", cc: 79 + i)
                    }
                }
            }

            section("SWITCHES · OFF / ON (127 / 0)") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 4) {
                    toggleRow("EXP switch", "CC 13", key: "expSw", cc: 13)
                    toggleRow("Pre-select menu", "CC 24", key: "preSel", cc: 24)
                    toggleRow("Unit mode", "CC 28", key: "unit", cc: 28)
                    toggleRow("Display mode", "CC 29", key: "display", cc: 29)
                    toggleRow("Drum play / stop", "CC 37", key: "drumPlay", cc: 37)
                    toggleRow("Tuner", "CC 60", key: "tuner", cc: 60)
                    toggleRow("Looper ½ speed", "CC 65", key: "lSpeed", cc: 65)
                    toggleRow("Looper reverse", "CC 66", key: "lRev", cc: 66)
                    toggleRow("Looper pre / post", "CC 71", key: "lPre", cc: 71)
                    toggleRow("Looper chain A / B", "CC 72", key: "lChain", cc: 72)
                    toggleRow("Screen lock", "CC 77", key: "lock", cc: 77)
                    toggleRow("Engage / bypass", "CC 78", key: "engage", cc: 78)
                }
            }

            section("BUTTONS · SEND ONCE") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
                    triggerRow("Bank −", "CC 22 = 127", cc: 22, value: 127)
                    triggerRow("Bank +", "CC 23 = 127", cc: 23, value: 127)
                    triggerRow("Patch −", "CC 26 = 127", cc: 26, value: 127)
                    triggerRow("Patch +", "CC 27 = 127", cc: 27, value: 127)
                    triggerRow("Scene 1", "CC 25 = 0", cc: 25, value: 0)
                    triggerRow("Scene 2", "CC 25 = 1", cc: 25, value: 1)
                    triggerRow("Scene 3", "CC 25 = 2", cc: 25, value: 2)
                    triggerRow("Tap tempo", "CC 76 = 127", cc: 76, value: 127)
                    triggerRow("Drum menu", "CC 36 = 127", cc: 36, value: 127)
                    triggerRow("Drum rhythm next", "CC 38 = 127", cc: 38, value: 127)
                    triggerRow("Looper menu", "CC 62 = 127", cc: 62, value: 127)
                    triggerRow("Looper rec / dub", "CC 63 = 127", cc: 63, value: 127)
                    triggerRow("Looper play / stop", "CC 64 = 127", cc: 64, value: 127)
                    triggerRow("Looper undo / redo", "CC 67 = 127", cc: 67, value: 127)
                    triggerRow("Looper clear", "CC 68 = 127", cc: 68, value: 127)
                }
            }

            section("LEVEL SLIDERS") {
                sliderRow("Drum volume", "CC 39", key: "drumVol", range: 0...127, unit: "")
                sliderRow("Looper rec level", "CC 69", key: "recLvl", range: 0...127, unit: "")
                sliderRow("Looper loop level", "CC 70", key: "loopLvl", range: 0...127, unit: "")
            }
        }
    }

    // MARK: - Control tab

    private var controlTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                StatusDot(color: control.isConnected ? Palette.green : Palette.muted.opacity(0.35))
                Text(control.isConnected ? "Ampero Control connected over Bluetooth: \(control.connectedName)" : "Ampero Control not connected. Connect on the Ampero Control page.")
                    .font(.system(size: 10))
                    .foregroundStyle(control.isConnected ? Palette.text : Palette.muted)
            }
            Text("The Ampero Control has no MIDI input. It is the sender: the app cannot push a MIDI message into it. The app talks to it over Bluetooth to read and write its banks and to set what each footswitch sends. Those banks and footswitches live on the Ampero Control page. What the Control can send out is below: every Control Change channel voice message the Stomp answers to. Program Change, notes and values can be set per footswitch on the Control page.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            section("HOTONE CC LIST · WHAT THE STOMP ANSWERS TO") {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(0..<128, id: \.self) { cc in
                        HStack(spacing: 8) {
                            Text(String(format: "CC %3d", cc))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(StompCC.name(for: cc) == nil ? Palette.muted.opacity(0.7) : Palette.accent)
                                .frame(width: 56, alignment: .leading)
                            Text(StompCC.name(for: cc) ?? "— not in the Hotone V2.0.0 list —")
                                .font(.system(size: 10))
                                .foregroundStyle(StompCC.name(for: cc) == nil ? Palette.muted : Palette.text)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Raw tab

    private var rawTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send any bytes straight to the selected Stomp MIDI output. Hex, spaces allowed. Examples:  B0 07 64  = CC 7 (patch volume) = 100.  C0 05  = Program Change 6.  F0 ... F7  = SysEx.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                TextField("B0 07 64", text: $rawHex)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.panel))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                    .onSubmit { sendRaw() }
                Button("Send bytes") { sendRaw() }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .disabled(rawHex.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !rawMessage.isEmpty {
                Text(rawMessage)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Send a single test tone: note on C4 (90 3C 64) then note off (80 3C 00)") {
                _ = midi.sendRaw([0x90, 0x3C, 0x64], label: "Lab: note on C4")
                _ = midi.sendRaw([0x80, 0x3C, 0x00], label: "Lab: note off C4")
            }
            .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
        }
    }

    private func sendRaw() {
        let bytes = parseHex(rawHex)
        guard !bytes.isEmpty else {
            rawMessage = "No bytes found. Use hex pairs, for example B0 07 64."
            return
        }
        let ok = midi.sendRaw(bytes, label: "Lab raw " + bytes.map { String(format: "%02X", $0) }.joined(separator: " "))
        rawMessage = ok ? "Sent \(bytes.count) byte(s): " + bytes.map { String(format: "%02X", $0) }.joined(separator: " ") : "Send failed: no Stomp MIDI output selected."
    }

    private func parseHex(_ text: String) -> [UInt8] {
        let clean = text.replacingOccurrences(of: "0x", with: " ").replacingOccurrences(of: ",", with: " ")
        let parts = clean.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
        var out: [UInt8] = []
        for part in parts {
            var token = String(part)
            if token.count > 2 && token.count % 2 == 0 {
                // "B00764" style: split into pairs.
                while token.count >= 2 {
                    let pair = String(token.prefix(2))
                    token.removeFirst(2)
                    if let v = UInt8(pair, radix: 16) { out.append(v) }
                }
            } else if let v = UInt8(token, radix: 16) {
                out.append(v)
            }
        }
        return out
    }

    // MARK: - Log bar

    private var logBar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("LAST MIDI MESSAGES")
                .font(.system(size: 8, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Palette.muted)
            ForEach(Array(midi.log.suffix(6).reversed())) { entry in
                HStack(spacing: 6) {
                    Text(entry.direction)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(entry.direction == "OUT" ? Palette.accent : Palette.teal)
                        .frame(width: 26, alignment: .leading)
                    Text(entry.text)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Palette.text.opacity(0.85))
                        .lineLimit(1)
                }
            }
            if midi.log.isEmpty {
                Text("Nothing sent or received yet.")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Palette.background)
    }

    // MARK: - Row building blocks

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .tracking(1.3)
                .foregroundStyle(Palette.muted)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    private func toggleRow(_ name: String, _ ccText: String, key: String, cc: Int) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(ccText)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 4)
            Toggle("", isOn: Binding(
                get: { isOn[key] ?? false },
                set: { newValue in
                    isOn[key] = newValue
                    _ = midi.sendCC(cc, newValue ? 127 : 0, label: "Lab: \(name) \(newValue ? "on" : "off") · CC \(cc)")
                }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(Palette.teal)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.03)))
    }

    private func triggerRow(_ name: String, _ ccText: String, cc: Int, value: Int) -> some View {
        Button {
            _ = midi.sendCC(cc, value, label: "Lab: \(name) · CC \(cc) = \(value)")
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                    Text(ccText)
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(_ name: String, _ ccText: String, key: String, range: ClosedRange<Int>, unit: String,
                           sendOnRelease: Bool = false, defaultSend: Bool = false) -> some View {
        let fallback = key == "tempo" ? 120.0 : Double(range.lowerBound)
        let current = values[key] ?? fallback
        return HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.text)
                .frame(width: 150, alignment: .leading)
            Text(ccText)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Palette.muted)
                .frame(width: 96, alignment: .leading)
            if sendOnRelease {
                Slider(value: Binding(
                    get: { values[key] ?? fallback },
                    set: { values[key] = $0 }),
                    in: Double(range.lowerBound)...Double(range.upperBound), step: 1,
                    onEditingChanged: { editing in
                        if !editing {
                            let v = Int(values[key] ?? 120)
                            midi.sendStompTempo(bpm: v)
                        }
                    })
                    .controlSize(.small)
            } else {
                Slider(value: Binding(
                    get: { values[key] ?? fallback },
                    set: { newValue in
                        values[key] = newValue
                        let cc = ccNumber(ccText)
                        _ = midi.sendCC(cc, Int(newValue), label: "Lab: \(name) \(Int(newValue)) · CC \(cc)")
                    }),
                    in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                    .controlSize(.small)
            }
            Text("\(Int(current))\(unit)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.accent)
                .frame(width: 56, alignment: .trailing)
        }
    }

    private func ccNumber(_ text: String) -> Int {
        Int(text.replacingOccurrences(of: "CC ", with: "")) ?? 0
    }

    private func patchText(_ number: Int) -> String {
        let z = max(0, number - 1)
        return String(format: "P%02d-%d", z / 3, z % 3 + 1)
    }

    private func slotName(_ i: Int) -> String {
        i < 6 ? "FX A\(i + 1)" : "FX B\(i - 5)"
    }
}
