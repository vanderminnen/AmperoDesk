import SwiftUI
import AppKit

/// Identifies the FX chain slot whose pedal window is open.
struct EffectSlotSheet: Identifiable {
    let id: Int
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Pedal colours: the colour word in the model name or in its Hotone description
/// (for example "orange phaser", "Green Drive"), else a colour for the module.
enum StompEffectTheme {
    private static let words: [(UInt32, [String])] = [
        (0xE07B1E, ["orange"]),
        (0x2F9E44, ["green"]),
        (0xD4B017, ["yellow"]),
        (0xC9A227, ["gold"]),
        (0x2F6FDE, ["blue"]),
        (0xC93A3A, ["red"]),
        (0x7B4BB7, ["purple", "violet"]),
        (0xE06AA0, ["pink"]),
        (0x2E9AA0, ["teal", "aqua"]),
        (0x8B5A2B, ["brown"]),
        (0xE6D3A3, ["cream"]),
        (0xE8E8E8, ["white"]),
        (0x9AA3AD, ["silver"]),
    ]

    private static let moduleColors: [String: UInt32] = [
        "DYN": 0x3D6EA8,
        "FREQ": 0x2E8F8A,
        "WAH": 0x7B4BB7,
        "DRV": 0xC9761F,
        "AMP": 0x6E2F2F,
        "PRE AMP": 0x6E2F2F,
        "CAB": 0x7A5A3A,
        "IR": 0x7A5A3A,
        "EQ": 0x2E8F8A,
        "MOD": 0x6C4AC4,
        "DLY": 0x2E63B8,
        "RVB": 0x4747B0,
        "VOL": 0x6B7280,
        "CLONE": 0xB04A8A,
        "NAM": 0x4B5563,
    ]

    static func baseColor(for effect: StompEffect) -> Color {
        let name = effect.name.lowercased()
        for (hex, keys) in words where keys.contains(where: { name.contains($0) }) {
            return Color(hex: hex)
        }
        let history = effect.history.lowercased()
        for (hex, keys) in words where keys.contains(where: { history.contains($0) }) {
            return Color(hex: hex)
        }
        if let hex = moduleColors[effect.module.uppercased()] { return Color(hex: hex) }
        return Color(hex: 0x4B5563)
    }
}

/// Large pedal-style window for one FX chain slot.
struct EffectEditorView: View {
    @EnvironmentObject var midi: StompMIDI
    @Environment(\.dismiss) private var dismiss
    let slot: Int
    @State private var showSaveConfirm = false
    @State private var showEmptyConfirm = false
    @State private var savedNotice: String?

    private var effect: StompEffect? {
        guard midi.slotCodes.indices.contains(slot), let code = midi.slotCodes[slot] else { return nil }
        return StompEffectLibrary.effect(code: code)
    }

    private var tint: Color {
        effect.map { StompEffectTheme.baseColor(for: $0) } ?? Palette.muted
    }

    private var slotLabel: String {
        (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
    }

    private var isOn: Bool {
        midi.slotStates.indices.contains(slot) ? midi.slotStates[slot] : false
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                pedalBody
                    .padding(24)
            }
        }
        .frame(width: 880, height: 660)
        .background(Palette.background)
        .alert("Save this patch on the Stomp?", isPresented: $showSaveConfirm) {
            Button("Save patch") { saveEdits() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The Stomp stores the current sound in \(patchTitle). This replaces the saved patch in that slot.")
        }
        .alert("Make FX slot \(slotLabel) empty?", isPresented: $showEmptyConfirm) {
            Button("Make slot empty", role: .destructive) { emptySlot() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The pedal leaves the slot at once and the sound changes. The patch on the Stomp keeps the pedal until you press Save to Stomp. Cancel changes puts it back.")
        }
    }

    private var patchTitle: String {
        let name = midi.currentPresetName.isEmpty ? "current patch" : "\"\(midi.currentPresetName)\""
        if let number = midi.currentPresetNumber {
            return String(format: "P%02d-%d", number / 3, number % 3 + 1) + " " + name
        }
        return name
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Text("FX SLOT \(slotLabel)")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(Palette.muted)
            if let number = midi.currentPresetNumber {
                Text(String(format: "· P%02d-%d", number / 3, number % 3 + 1))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.accent)
            }
            if midi.pendingEditCount > 0 {
                Text("● PREVIEW · \(midi.pendingEditCount) unsaved")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.accent.opacity(0.18)))
                    .overlay(Capsule().stroke(Palette.accent.opacity(0.5), lineWidth: 1))
            }
            Spacer()
            Text("Scene \(midi.currentScene + 1)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
            if effect != nil {
                Button {
                    showEmptyConfirm = true
                } label: { Label("Make slot empty", systemImage: "trash") }
                    .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                    .help("Remove the pedal from FX slot \(slotLabel). The sound changes at once; Save to Stomp keeps it.")
            }
            Button("Close") { dismiss() }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Palette.sidebar)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.stroke).frame(height: 1) }
    }

    private var pedalBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if let effect {
                historyBox(effect.history)
                if effect.params.isEmpty {
                    Text("The Hotone Effect List lists no editable parameters for this model.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.8))
                } else {
                    controlsPanel(effect.params)
                }
            } else {
                Text("No effect data for this slot.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.85))
            }
            footer
        }
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(tint)
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.24), Color.clear, Color.black.opacity(0.42)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.55), radius: 18, y: 10)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            PedalTypeIcon(kind: PedalKind.of(module: effect?.module, group: effect?.group,
                                             name: effect?.name ?? midi.slotNames[slot]),
                          size: 58, off: !isOn)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.22)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
                .help(PedalKind.of(module: effect?.module, group: effect?.group, name: effect?.name).title)
            VStack(alignment: .leading, spacing: 5) {
                Text((effect?.name ?? midi.slotNames[slot] ?? "Effect").uppercased())
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
                HStack(spacing: 6) {
                    Text(slotLabel)
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    if let effect {
                        Text("·")
                        Text(effect.module.uppercased())
                        if !effect.group.isEmpty {
                            Text("·")
                            Text(effect.group)
                        }
                    }
                    if !midi.currentPresetName.isEmpty {
                        Text("·")
                        Text(midi.currentPresetName)
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
            }
            Spacer(minLength: 10)
            Text(isOn ? "ON" : "OFF")
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(isOn ? Color.black.opacity(0.85) : Color.white.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(isOn ? Color.white.opacity(0.85) : Color.black.opacity(0.32))
                )
                .overlay(Capsule().stroke(Color.white.opacity(0.4), lineWidth: 1))
        }
    }

    private func historyBox(_ history: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ABOUT THIS EFFECT · HOTONE EFFECT LIST")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.3)
                .foregroundStyle(Color.white.opacity(0.7))
            if history.isEmpty {
                Text("No history text in the Hotone Effect List for this model.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.75))
            } else {
                Text(history)
                    .font(.system(size: 12.5))
                    .lineSpacing(2)
                    .foregroundStyle(Color.white.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.24)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func controlsPanel(_ params: [StompEffectParam]) -> some View {
        let columns = [GridItem(.adaptive(minimum: 116, maximum: 150), spacing: 14, alignment: .top)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
            ForEach(params, id: \.id) { param in
                control(for: param)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.34)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    @ViewBuilder
    private func control(for param: StompEffectParam) -> some View {
        let current = value(for: param)
        let change: (Double) -> Void = { newValue in
            set(param, newValue)
        }
        if param.type == 3 || (param.type == 2 && param.options.count == 2) {
            PedalToggle(param: param, value: current, action: change)
        } else if param.type == 2 {
            PedalSelector(param: param, value: current, action: change)
        } else if param.type == 4 {
            PedalSlider(param: param, value: current, action: change)
        } else {
            PedalKnob(param: param, value: current, accent: tint, action: change)
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 16) {
            Button {
                midi.toggleSlot(slot)
            } label: {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.62), Color(white: 0.38)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 54, height: 54)
                    Circle()
                        .stroke(Color.black.opacity(0.45), lineWidth: 2)
                        .frame(width: 54, height: 54)
                    Circle()
                        .fill(Color.black.opacity(0.25))
                        .frame(width: 26, height: 26)
                }
                .shadow(color: Color.black.opacity(0.5), radius: 4, y: 3)
            }
            .buttonStyle(.plain)
            .help(isOn ? "Turn this slot off (CC \(StompCC.slotBase + slot))" : "Turn this slot on (CC \(StompCC.slotBase + slot))")
            VStack(alignment: .leading, spacing: 2) {
                Text("\(slotLabel) FOOTSWITCH")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(Color.white.opacity(0.8))
                Text(isOn ? "Slot is on. Press to turn it off." : "Slot is off. Press to turn it on.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.8))
            }
            Spacer(minLength: 10)
            VStack(alignment: .trailing, spacing: 8) {
                Text(savedNotice ?? (midi.pendingEditCount > 0
                    ? "Preview: the sound changes live. Undo steps back one change. Save keeps them. Cancel changes puts everything back."
                    : "Changes play live on the Stomp (preview). Undo steps back, Save keeps them, or Cancel changes to undo them all."))
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 360, alignment: .trailing)
                HStack(spacing: 8) {
                    Button {
                        midi.undoEdit()
                    } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                        .keyboardShortcut("z", modifiers: .command)
                        .disabled(midi.undoSteps.isEmpty)
                        .help(midi.undoTarget.map { "Undo: \($0) (⌘Z)" } ?? "Nothing to undo (⌘Z)")
                    Button {
                        midi.redoEdit()
                    } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                        .keyboardShortcut("z", modifiers: [.command, .shift])
                        .disabled(midi.redoSteps.isEmpty)
                        .help(midi.redoTarget.map { "Redo: \($0) (⇧⌘Z)" } ?? "Nothing to redo (⇧⌘Z)")
                    Button {
                        cancelEdits()
                    } label: { Label("Cancel changes", systemImage: "arrow.uturn.backward.circle") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(midi.pendingEditCount == 0)
                        .help("Undo every change since the patch was loaded and close this window")
                    Button {
                        showSaveConfirm = true
                    } label: { Label("Save to Stomp", systemImage: "square.and.arrow.down") }
                        .buttonStyle(PillButtonStyle(color: Palette.green, filled: true, compact: true))
                        .disabled(midi.pendingEditCount == 0)
                        .help("Store the current sound in this patch on the Stomp")
                }
            }
        }
        .padding(.top, 2)
    }

    private func cancelEdits() {
        midi.discardPendingEdits()
        savedNotice = nil
        dismiss()
    }

    private func emptySlot() {
        guard midi.clearSlot(slot) else { return }
        savedNotice = nil
        dismiss()
    }

    private func saveEdits() {
        guard midi.saveCurrentPatch() else { return }
        if midi.pendingSend != nil {
            savedNotice = "Save \(patchTitle) waits for your answer. Press fuck, yeah to store it on the Stomp, or fuck, no to keep the old patch."
        }
    }

    private func value(for param: StompEffectParam) -> Double {
        let v = midi.parameterValue(slot: slot, param: param.id)
        if v == 0 && param.defaultValue != 0 && midi.effectValues.allSatisfy({ $0 == 0 }) {
            return param.defaultValue
        }
        return v
    }

    private func set(_ param: StompEffectParam, _ newValue: Double) {
        let label = "\(slotLabel) \(effect?.name ?? "") · \(param.name) = \(EffectValueText.format(newValue, param: param))"
        midi.setEffectParameter(slot: slot, param: param.id, value: newValue, label: label)
    }
}

// MARK: - Value text

enum EffectValueText {
    static func format(_ value: Double, param: StompEffectParam) -> String {
        if param.isOption {
            let index = min(max(Int(value.rounded()), 0), max(param.options.count - 1, 0))
            return param.options.indices.contains(index) ? param.options[index] : "\(index)"
        }
        let text: String
        if param.step >= 1 {
            text = String(format: "%.0f", value)
        } else if param.step >= 0.1 {
            text = String(format: "%.1f", value)
        } else {
            text = String(format: "%.2f", value)
        }
        return param.unit.isEmpty ? text : text + " " + param.unit
    }

    static func knobText(_ value: Double, param: StompEffectParam) -> String {
        if param.step >= 1 { return String(format: "%.0f", value) }
        if param.step >= 0.1 { return String(format: "%.1f", value) }
        return String(format: "%.2f", value)
    }
}

// MARK: - Controls

struct PedalKnob: View {
    let param: StompEffectParam
    let value: Double
    let accent: Color
    let action: (Double) -> Void
    @State private var dragStart: Double?

    private var fraction: Double {
        let span = param.max - param.min
        guard span > 0 else { return 0 }
        return min(max((value - param.min) / span, 0), 1)
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.13), Color(white: 0.07)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 66, height: 66)
                Circle()
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
                    .frame(width: 66, height: 66)
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 76, height: 76)
                    .rotationEffect(.degrees(135))
                Circle()
                    .trim(from: 0, to: max(0.75 * fraction, 0.001))
                    .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 76, height: 76)
                    .rotationEffect(.degrees(135))
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: 3, height: 20)
                    .offset(y: -17)
                    .rotationEffect(.degrees(-135 + 270 * fraction))
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 26, height: 26)
            }
            .frame(width: 80, height: 80)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if dragStart == nil { dragStart = value }
                        let span = param.max - param.min
                        let raw = (dragStart ?? value) - Double(gesture.translation.height) / 130 * span
                        let clamped = min(max(raw, param.min), param.max)
                        let snapped = param.min + ((clamped - param.min) / max(param.step, 0.0001)).rounded() * max(param.step, 0.0001)
                        let bounded = min(max(snapped, param.min), param.max)
                        if abs(bounded - value) > 0.00001 { action(bounded) }
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .help(param.help.isEmpty ? "Drag up or down to change \(param.name)" : param.help)
            Text(param.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(minHeight: 26, alignment: .top)
            Text(EffectValueText.knobText(value, param: param) + (param.unit.isEmpty ? "" : " \(param.unit)"))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
    }
}

struct PedalSlider: View {
    let param: StompEffectParam
    let value: Double
    let action: (Double) -> Void

    private var binding: Binding<Double> {
        Binding(get: { value }, set: { newValue in
            let snapped = param.min + ((newValue - param.min) / max(param.step, 0.0001)).rounded() * max(param.step, 0.0001)
            let bounded = min(max(snapped, param.min), param.max)
            if abs(bounded - value) > 0.00001 { action(bounded) }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(param.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                Spacer(minLength: 4)
                Text(EffectValueText.knobText(value, param: param) + (param.unit.isEmpty ? "" : " \(param.unit)"))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.8))
            }
            Slider(value: binding, in: param.min...max(param.max, param.min + 0.001))
                .controlSize(.small)
                .tint(Color.white.opacity(0.85))
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(param.help.isEmpty ? param.name : param.help)
    }
}

struct PedalToggle: View {
    let param: StompEffectParam
    let value: Double
    let action: (Double) -> Void

    private var isOn: Bool { value.rounded() >= 1 }
    private var labels: (String, String) {
        let first = param.options.indices.contains(0) ? param.options[0] : "Off"
        let second = param.options.indices.contains(1) ? param.options[1] : "On"
        return (first, second)
    }

    var body: some View {
        VStack(spacing: 6) {
            Button {
                action(isOn ? 0 : 1)
            } label: {
                VStack(spacing: 5) {
                    ZStack(alignment: isOn ? .trailing : .leading) {
                        Capsule()
                            .fill(isOn ? Color.black.opacity(0.72) : Color.black.opacity(0.35))
                            .frame(width: 58, height: 28)
                        Capsule()
                            .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.68)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: 24, height: 24)
                            .padding(2)
                            .shadow(color: Color.black.opacity(0.4), radius: 2, y: 1)
                    }
                    Text(isOn ? labels.1 : labels.0)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white.opacity(isOn ? 0.95 : 0.65))
                }
            }
            .buttonStyle(.plain)
            .help(param.help.isEmpty ? "Switch \(param.name) on or off" : param.help)
            Text(param.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(minHeight: 26, alignment: .top)
        }
        .frame(maxWidth: .infinity)
    }
}

struct PedalSelector: View {
    let param: StompEffectParam
    let value: Double
    let action: (Double) -> Void

    private var index: Int {
        min(max(Int(value.rounded()), 0), max(param.options.count - 1, 0))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(param.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(2)
            Menu {
                ForEach(param.options.indices, id: \.self) { optionIndex in
                    Button(param.options[optionIndex]) {
                        if optionIndex != index { action(Double(optionIndex)) }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(param.options.indices.contains(index) ? param.options[index] : "—")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(Color.white.opacity(0.92))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.42)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(param.help.isEmpty ? param.name : param.help)
    }
}
