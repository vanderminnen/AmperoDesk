import SwiftUI

/// Sheet: all global settings of the Ampero II Stomp. Global settings belong
/// to the whole pedal, not to a patch. The pedal has seven groups; the list on
/// the left picks one, and only that group is drawn. The Stomp answers a set
/// command with nothing, so the app shows the value it sent.
struct GlobalSettingsSheet: View {
    @EnvironmentObject var midi: StompMIDI
    @ObservedObject var store: GlobalSettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var page = GlobalSettings.groups[0].id

    private static let eqPage = "eq"
    private static let pages: [(id: String, title: String, icon: String)] =
        GlobalSettings.groups.map { (id: $0.id, title: $0.title, icon: $0.icon) }
        + [(id: eqPage, title: "Global EQ", icon: "slider.vertical.3")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider().overlay(Palette.stroke)
            HStack(alignment: .top, spacing: 14) {
                pageList
                Divider().overlay(Palette.stroke)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !store.known && !store.reading {
                            Text("No global settings read yet. Press Read all settings to load them from the Stomp.")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Palette.muted)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.panel))
                        }
                        if page == Self.eqPage {
                            eqCard
                        } else if let group = GlobalSettings.groups.first(where: { $0.id == page }) {
                            groupCard(group)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            footer
        }
        .padding(22)
        .frame(width: 960, height: 600, alignment: .leading)
        .background(Palette.background)
        .onAppear {
            if midi.isOutputConnected { midi.readGlobals() }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Global settings on the Stomp")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("Settings for the whole pedal, not for one patch. They stay on the Stomp.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            HStack(spacing: 8) {
                StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.4))
                Text(midi.isOutputConnected ? "Stomp output connected." : "No Stomp MIDI output.")
                    .font(.system(size: 11))
                    .foregroundStyle(midi.isOutputConnected ? Palette.text : Palette.red)
            }
            Button {
                midi.readGlobals()
            } label: { Label("Read all settings", systemImage: "arrow.clockwise") }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .disabled(!midi.isOutputConnected || store.reading)
                .help("Ask the Stomp for every global setting and the Global EQ.")
        }
    }

    /// Left list: one line per group.
    private var pageList: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Self.pages, id: \.id) { item in
                Button {
                    page = item.id
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 16)
                        Text(item.title)
                            .font(.system(size: 12, weight: page == item.id ? .semibold : .medium))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(page == item.id ? Palette.text : Palette.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(page == item.id ? Palette.panelRaised : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 172, alignment: .leading)
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 10) {
            if store.reading { ProgressView().controlSize(.small) }
            Text(store.status.isEmpty
                 ? "Pick a value to send it to the Stomp. A setting changes on the pedal at once. Undo puts the last change back."
                 : store.status)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(store.statusOK ? Palette.green : Palette.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Button {
                midi.undoGlobalEdit()
            } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                .keyboardShortcut("z", modifiers: .command)
                .disabled(midi.globalUndo.isEmpty)
                .help(midi.globalUndoTarget.map { "Undo: \($0) (⌘Z)" } ?? "Nothing to undo (⌘Z)")
            Button {
                midi.redoGlobalEdit()
            } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(midi.globalRedo.isEmpty)
                .help(midi.globalRedoTarget.map { "Redo: \($0) (⇧⌘Z)" } ?? "Nothing to redo (⇧⌘Z)")
            Button("Close") { dismiss() }
                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
        }
    }

    // MARK: - One group of settings

    private func groupCard(_ group: GlobalGroup) -> some View {
        let ctrlMode = store.value(GlobalSettings.ctrlMode)
        return Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 7) {
                SectionTitle(title: group.title, icon: group.icon)
                ForEach(group.params) { param in
                    if param.mode == nil || ctrlMode == nil || param.mode == ctrlMode {
                        row(param)
                    }
                }
                if let note = group.note {
                    Text(note)
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ param: GlobalParam) -> some View {
        let value = store.value(param)
        let ctrlMode = store.value(GlobalSettings.ctrlMode)
        let suffix: String = {
            guard param.mode != nil, ctrlMode == nil else { return "" }
            return param.mode == 1 ? " (Single FS)" : " (Dual FS)"
        }()
        HStack(spacing: 10) {
            Text(param.name + suffix)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.text)
                .frame(width: 180, alignment: .leading)
            Spacer(minLength: 10)
            control(param, value: value)
        }
        .frame(minHeight: 24)
    }

    @ViewBuilder
    private func control(_ param: GlobalParam, value: Int?) -> some View {
        let live = midi.isOutputConnected && value != nil
        switch param.kind {
        case .onOff:
            let on = value == 1
            HStack(spacing: 8) {
                if value == nil {
                    Text("not read").font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
                Button(on ? "On" : "Off") {
                    _ = midi.setGlobal(param, value: on ? 0 : 1)
                }
                .buttonStyle(PillButtonStyle(color: Palette.green, filled: on, compact: true))
                .disabled(!live)
            }

        case .options, .choices:
            menu(param, choices: param.choices, value: value, live: live)

        case .fsFunction:
            menu(param, choices: GlobalFS.choices.map { (value: $0, label: GlobalFS.name($0)) }, value: value, live: live)

        case .colors(let colors):
            HStack(spacing: 7) {
                ForEach(Array(colors.enumerated()), id: \.offset) { index, hex in
                    let selected = value == index
                    Button {
                        _ = midi.setGlobal(param, value: index)
                    } label: {
                        Circle()
                            .fill(Color(hex: UInt32(hex.dropFirst(), radix: 16) ?? 0))
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Palette.text.opacity(selected ? 0.95 : 0), lineWidth: 2).padding(-3))
                            .opacity(value == nil || selected ? 1 : 0.55)
                    }
                    .buttonStyle(.plain)
                    .disabled(!live)
                    .help("Color \(index + 1)")
                }
                Text(value == nil ? "not read" : param.describe(value ?? 0))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.text)
            }
            .frame(width: 300, alignment: .leading)

        case .level(let range), .range(let range, _):
            GlobalSlider(param: param, value: value, range: range)
                .disabled(!live)
        }
    }

    /// Drop-down menu for a setting with a fixed list of choices.
    @ViewBuilder
    private func menu(_ param: GlobalParam, choices: [(value: Int, label: String)], value: Int?, live: Bool) -> some View {
        Picker(param.name, selection: Binding(
            get: { value ?? choices.first?.value ?? 0 },
            set: { newValue in _ = midi.setGlobal(param, value: newValue) }
        )) {
            ForEach(choices, id: \.value) { choice in
                Text(choice.label).tag(choice.value)
            }
            if let value, !choices.contains(where: { $0.value == value }) {
                Text(param.describe(value)).tag(value)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: 300, alignment: .leading)
        .disabled(!live)
    }

    // MARK: - Global EQ

    private var eqCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    SectionTitle(title: "Global EQ", subtitle: "8 bands for the whole Stomp", icon: "slider.vertical.3")
                    Spacer(minLength: 0)
                    Button("Reset EQ") { midi.resetEq() }
                        .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                        .disabled(!midi.isOutputConnected || !store.eqKnown)
                        .help("Reset the Global EQ to its defaults. Undo puts the old values back.")
                }
                if store.eqKnown {
                    HStack(spacing: 10) {
                        let on = store.eqOn()
                        Button(on ? "EQ On" : "EQ Off") { midi.setEqOn(!on) }
                            .buttonStyle(PillButtonStyle(color: Palette.green, filled: on, compact: true))
                            .disabled(!midi.isOutputConnected)
                        Text("Volume")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.text)
                        EqSlider(index: GlobalEQ.volume, value: store.eqValue(GlobalEQ.volume),
                                 range: 0...100, decimals: 0)
                            .frame(maxWidth: .infinity)
                    }
                    HStack(spacing: 8) {
                        Text("Band").frame(width: 78, alignment: .leading)
                        Text("On").frame(width: 46, alignment: .leading)
                        Text("Freq (Hz)").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Q").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Gain (dB)").frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    ForEach(GlobalEQ.bands) { band in
                        eqBandRow(band)
                    }
                    Text("Values as in the Hotone software. The Q range 0.1–10 and gain range −15…+15 dB are not confirmed on the Stomp.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(store.reading ? "Reading the Global EQ…" : "Press Read all settings to see the Global EQ.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                }
            }
        }
    }

    private func eqBandRow(_ band: GlobalEQ.Band) -> some View {
        let on = store.eqValue(band.on) >= 0.5
        return HStack(spacing: 8) {
            Text(band.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.text)
                .frame(width: 78, alignment: .leading)
            Button(on ? "On" : "Off") { midi.setEqValue(band.on, on ? 0 : 1) }
                .buttonStyle(PillButtonStyle(color: Palette.green, filled: on, compact: true))
                .disabled(!midi.isOutputConnected)
                .frame(width: 46, alignment: .leading)
            EqSlider(index: band.freq, value: store.eqValue(band.freq), range: 20...20000, decimals: 0)
                .frame(maxWidth: .infinity)
            EqSlider(index: band.q, value: store.eqValue(band.q), range: 0.1...10, decimals: 2)
                .frame(maxWidth: .infinity)
            if let gain = band.gain {
                EqSlider(index: gain, value: store.eqValue(gain), range: -15...15, decimals: 1)
                    .frame(maxWidth: .infinity)
            } else {
                Text("—")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted.opacity(0.6))
                    .frame(width: 46, alignment: .trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

/// Slider drawn by the app (a track, a filled part and a knob). It reacts to a
/// drag only. A SwiftUI Slider would add tick marks (very slow for wide ranges)
/// and would change its value when the mouse wheel scrolls over the sheet.
private struct DragSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let enabled: Bool
    let onChanged: (Double) -> Void
    let onEnded: (Double) -> Void
    @State private var dragValue: Double?

    /// Value at a drag position `x` inside a track of `inner` width.
    private func value(at x: CGFloat, inner: CGFloat) -> Double {
        let span = range.upperBound - range.lowerBound
        let f = min(max((x - 7) / inner, 0), 1)
        return range.lowerBound + f * span
    }

    var body: some View {
        let span = range.upperBound - range.lowerBound
        let shown = dragValue ?? value
        let fraction = span > 0 ? min(max((shown - range.lowerBound) / span, 0), 1) : 0
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = geo.size.height
            let inner = max(w - 14, 1)
            let x = inner * fraction
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.white.opacity(enabled ? 0.14 : 0.07))
                    .frame(width: inner, height: 4)
                    .offset(x: 7, y: h / 2 - 2)
                Capsule()
                    .fill(Palette.accent.opacity(enabled ? 1 : 0.4))
                    .frame(width: x, height: 4)
                    .offset(x: 7, y: h / 2 - 2)
                Circle()
                    .fill(Color.white.opacity(enabled ? 0.96 : 0.55))
                    .frame(width: 14, height: 14)
                    .offset(x: x, y: h / 2 - 7)
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard enabled, span > 0 else { return }
                    let v = value(at: gesture.location.x, inner: inner)
                    dragValue = v
                    onChanged(v)
                }
                .onEnded { gesture in
                    guard enabled, span > 0 else { return }
                    dragValue = nil
                    onEnded(value(at: gesture.location.x, inner: inner))
                })
        }
        .frame(height: 20)
    }
}

/// Slider for a global setting with a number range (dB level, BPM, volume).
/// The value goes to the Stomp when the slider is released, not on every step.
private struct GlobalSlider: View {
    @EnvironmentObject var midi: StompMIDI
    let param: GlobalParam
    let value: Int?
    let range: ClosedRange<Int>
    @State private var draft = 0.0
    @State private var dragging = false

    var body: some View {
        let live = midi.isOutputConnected && value != nil
        let shown = dragging ? Int(draft.rounded()) : (value ?? range.lowerBound)
        HStack(spacing: 8) {
            DragSlider(value: Double(value ?? range.lowerBound),
                       range: Double(range.lowerBound)...Double(range.upperBound),
                       enabled: live,
                       onChanged: { raw in
                           draft = raw
                           dragging = true
                       },
                       onEnded: { raw in
                           dragging = false
                           let v = min(max(Int(raw.rounded()), range.lowerBound), range.upperBound)
                           if v != value { _ = midi.setGlobal(param, value: v) }
                       })
                .frame(width: 212)
            Text(value == nil ? "not read" : param.describe(shown))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.text)
                .frame(width: 80, alignment: .leading)
        }
    }
}

/// Slider for one Global EQ value (f32). Sends the value on release.
private struct EqSlider: View {
    @EnvironmentObject var midi: StompMIDI
    let index: Int
    let value: Float
    let range: ClosedRange<Double>
    let decimals: Int
    @State private var draft = 0.0
    @State private var dragging = false

    var body: some View {
        let current = dragging ? draft : Double(value)
        HStack(spacing: 4) {
            DragSlider(value: Double(value),
                       range: range,
                       enabled: midi.isOutputConnected,
                       onChanged: { raw in
                           draft = raw
                           dragging = true
                       },
                       onEnded: { raw in
                           dragging = false
                           let scale = pow(10, Double(decimals))
                           let clamped = min(max(raw, range.lowerBound), range.upperBound)
                           let rounded = (clamped * scale).rounded() / scale
                           if Float(rounded) != value { midi.setEqValue(index, Float(rounded)) }
                       })
            Text(text(current))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.text)
                .frame(width: 46, alignment: .trailing)
        }
    }

    private func text(_ v: Double) -> String {
        decimals == 0 ? String(format: "%.0f", v) : String(format: "%.\\(decimals)f", v)
    }
}
