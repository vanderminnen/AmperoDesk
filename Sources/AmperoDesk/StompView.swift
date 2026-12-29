import SwiftUI
import CoreMIDI
import AppKit

struct StompView: View {
    @EnvironmentObject var midi: StompMIDI
    @EnvironmentObject var control: AmperoControlBLE
    @EnvironmentObject var bridge: BLEMidiBridge

    /// Bank the user browsed to. nil = the selector follows the patch on the Stomp.
    @State private var browseBank: Int?
    /// Bank the patch selector shows: the browsed bank, or else the bank of the
    /// patch that is loaded on the Stomp.
    private var bank: Int { browseBank ?? (midi.currentPresetNumber.map { $0 / 3 } ?? 0) }
    @State private var stompMode = true
    @State private var editingSlot: EffectSlotSheet?
    @State private var replacingSlot: EffectSlotSheet?
    @State private var showPedalView = false
    @State private var showNamSlots = false
    @State private var showGlobalSettings = false
    @State private var halfSpeed = false
    @State private var reverse = false
    @State private var looperPre = false
    @State private var looperChainB = false
    @State private var recLevel = 70
    @State private var loopLevel = 80
    @State private var tempo = 120
    @State private var patchVolume = 100
    @State private var bypassEngaged = true
    @State private var pushMessage: String?
    @State private var drumPlaying = false
    @State private var drumOpen = false
    @State private var drumVolume = 70
    @State private var drumRhythm = 1
    /// The Ampero Control card shows by default. Hide sets this to false,
    /// so the card can be removed and shown again at any time.
    @AppStorage("stompShowControlCard") private var showControlCard = true

    private var connected: Bool { midi.isOutputConnected }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    connectionBar
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 14) {
                            patchesCard
                            scenesAndModeCard
                            stompFootswitchCard
                            if showControlCard {
                                controlToStompCard
                            } else {
                                controlCardHiddenBar
                            }
                        }
                        VStack(spacing: 14) {
                            looperCard
                            tuningCard
                            drumCard
                        }
                    }
                    fxChainCard
                    namCard
                    LogPanel(midi: midi, height: 170)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .alert("Cannot push to the Ampero II Stomp", isPresented: Binding(
            get: { pushMessage != nil },
            set: { if !$0 { pushMessage = nil } }
        )) {
            Button("OK", role: .cancel) { pushMessage = nil }
        } message: {
            Text(pushMessage ?? "")
        }
        .sheet(item: $editingSlot) { selection in
            EffectEditorView(slot: selection.id)
                .environmentObject(midi)
        }
        .sheet(item: $replacingSlot) { selection in
            EffectPickerView(slot: selection.id)
                .environmentObject(midi)
        }
        .sheet(isPresented: $showPedalView) {
            PedalWindowView()
                .environmentObject(midi)
        }
        .sheet(isPresented: $showNamSlots) {
            NamSlotsSheet()
                .environmentObject(midi)
        }
        .sheet(isPresented: $showGlobalSettings) {
            GlobalSettingsSheet(store: midi.globals)
                .environmentObject(midi)
        }
        .onChange(of: midi.currentPresetNumber) { _ in
            // The Stomp loaded another patch (patch change, Patch ±, Bank ±, or a
            // footswitch): drop the browsed bank, so the selector follows the patch.
            browseBank = nil
        }
        .onChange(of: midi.lastInputMessage) { message in
            // The Stomp sends the drum rhythm (CC 38) when it changes on the pedal.
            if message.count == 3, message[0] & 0xF0 == 0xB0, Int(message[1]) == StompCC.drumRhythm {
                drumRhythm = min(max(Int(message[2]), 1), 100)
            }
        }
    }

    // MARK: - Header and connection

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ampero II Stomp")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("Direct control over USB MIDI. Connect the Stomp with a USB cable, then choose its MIDI port below.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            // Global settings live in a sheet: one button here instead of a
            // whole card in the column below.
            HStack(spacing: 6) {
                if midi.globals.reading { ProgressView().controlSize(.small) }
                Button {
                    showGlobalSettings = true
                } label: { Label("Global settings", systemImage: "gearshape.2") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                    .help(midi.globals.status.isEmpty
                          ? "Global settings for the whole Stomp: input and output modes, USB audio levels, footswitch and MIDI options, drum machine, display, and the Global EQ. These stay on the pedal; they are not part of a patch."
                          : "\(midi.globals.status) Global settings for the whole Stomp: input and output modes, USB audio levels, footswitch and MIDI options, drum machine, display, and the Global EQ.")
            }
            // After a change in this workspace the edits wait in the Stomp edit
            // buffer. Push stores them in the patch on the pedal.
            VStack(alignment: .trailing, spacing: 3) {
                Button {
                    pushToStomp()
                } label: { Label("Push to Ampero II Stomp", systemImage: "arrow.up.to.line") }
                    .buttonStyle(PillButtonStyle(color: Palette.green, filled: midi.pendingEditCount > 0, compact: true))
                    .disabled(!connected || midi.pendingEditCount == 0)
                    .help(midi.pendingEditCount > 0
                          ? "Store \(midi.pendingEditCount) unsaved change\(midi.pendingEditCount == 1 ? "" : "s") in \(patchTitle) on the Stomp. The Stomp asks you to confirm."
                          : "No unsaved changes. Make a change in this workspace first.")
                Text(midi.pendingEditCount > 0
                     ? "\(midi.pendingEditCount) unsaved change\(midi.pendingEditCount == 1 ? "" : "s") · preview only"
                     : "No unsaved changes")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(midi.pendingEditCount > 0 ? Palette.accent : Palette.muted)
            }
            HStack(spacing: 7) {
                StatusDot(color: connected ? Palette.green : Palette.muted.opacity(0.5))
                Text(connected ? "MIDI ready" : "Not connected")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(connected ? Palette.green : Palette.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 16)
    }

    /// The open patch on the Stomp, e.g. "P00-1 \"Ampero Strikes!\"".
    private var patchTitle: String {
        let name = midi.currentPresetName.isEmpty ? "current patch" : "\"\(midi.currentPresetName)\""
        if let number = midi.currentPresetNumber {
            return String(format: "P%02d-%d", number / 3, number % 3 + 1) + " " + name
        }
        return name
    }

    /// Store the preview changes in the patch on the Stomp. The Stomp asks
    /// "fuck, yeah" / "fuck, no" before it writes the patch.
    private func pushToStomp() {
        guard !midi.saveCurrentPatch() else { return }
        pushMessage = midi.isOutputConnected
            ? "The patch number is not read yet. Open the patch on the Stomp and try again."
            : "No MIDI output is chosen. Choose the Ampero II Stomp in MIDI output first."
    }

    private var connectionBar: some View {
        Panel(padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: "cable.connector")
                    .foregroundStyle(Palette.teal)
                    .font(.system(size: 15, weight: .semibold))
                Text("MIDI output")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Picker("", selection: Binding<MIDIUniqueID?>(
                    get: { midi.selectedDestinationID },
                    set: { midi.selectedDestinationID = $0 }
                )) {
                    Text("Choose a device…").tag(MIDIUniqueID?.none)
                    ForEach(midi.destinations) { endpoint in
                        Text(endpoint.displayName + (endpoint.isOffline ? " (offline)" : ""))
                            .tag(MIDIUniqueID?.some(endpoint.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 360)
                .disabled(midi.destinations.isEmpty)
                Button {
                    midi.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false))
                Spacer(minLength: 8)
                Text("Channel 1")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
                if midi.destinations.isEmpty {
                    Text("No MIDI destinations found. Connect the Stomp by USB, then press Refresh.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.accent)
                }
            }
        }
    }

    // MARK: - Patches

    private var patchesCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Patches", subtitle: "300 presets · 3 per bank", icon: "square.grid.3x3")
                clickHint("Click here to switch the Stomp to Patch mode") { switchUnitMode(stomp: false) }
                HStack(spacing: 8) {
                    Button {
                        browseBank = max(0, bank - 1)
                    } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
                        .disabled(bank == 0)

                    TextField("Bank", value: Binding(
                        get: { bank + 1 },
                        set: { browseBank = min(max($0 - 1, 0), 99) }
                    ), format: .number)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .frame(width: 42)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.panelRaised))

                    Button {
                        browseBank = min(99, bank + 1)
                    } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
                        .disabled(bank == 99)

                    Text("Bank \(String(format: "%02d", bank))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.muted)

                    Spacer()
                    Button("Bank −") {
                        browseBank = nil
                        sendControl(StompCC.bankDown, label: "Bank down")
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button("Bank +") {
                        browseBank = nil
                        sendControl(StompCC.bankUp, label: "Bank up")
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                }
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { patch in
                        let presetNumber = bank * 3 + patch + 1
                        let label = String(format: "P%02d-%d", bank, patch + 1)
                        Button {
                            browseBank = nil
                            midi.sendStompPreset(number: presetNumber)
                        } label: {
                            VStack(spacing: 2) {
                                Text(label)
                                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                                Text("Preset \(presetNumber)")
                                    .font(.system(size: 10, weight: .medium))
                                    .opacity(0.65)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                        }
                        .buttonStyle(PatchButtonStyle(color: Palette.accent))
                    }
                }
                currentPatchStrip
                HStack(spacing: 8) {
                    Button {
                        browseBank = nil
                        midi.sendCC(StompCC.patchDown, 127, label: "Patch down")
                    } label: { Label("Patch −", systemImage: "minus") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button {
                        browseBank = nil
                        midi.sendCC(StompCC.patchUp, 127, label: "Patch up")
                    } label: { Label("Patch +", systemImage: "plus") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button {
                        midi.sendCC(StompCC.preSelect, 127, label: "Pre-select menu")
                    } label: { Label("Pre-select", systemImage: "list.bullet") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Spacer()
                    Text("Sends CC 0 then PC")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.8))
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { switchUnitMode(stomp: false) }
    }

    private var currentPatchStrip: some View {
        HStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.teal)
            VStack(alignment: .leading, spacing: 2) {
                Text("PATCH ON THE STOMP")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.muted)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let number = midi.currentPresetNumber {
                        Text(String(format: "P%02d-%d", number / 3, number % 3 + 1))
                            .font(.system(size: 30, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Palette.accent)
                            .fixedSize()
                    }
                    Text(currentPatchName)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                }
            }
            Spacer(minLength: 8)
            Button {
                midi.requestCurrentPreset()
            } label: { Label("Read name", systemImage: "arrow.clockwise") }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .disabled(!connected)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.panelRaised))
    }

    private var currentPatchName: String {
        if !midi.currentPresetName.isEmpty { return midi.currentPresetName }
        if !connected { return "No MIDI device connected" }
        if midi.currentPresetNumber != nil { return "Reading patch name…" }
        return "Pick a patch or press Read name"
    }

    // MARK: - Scenes and mode

    private var scenesAndModeCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Scenes & unit mode", icon: "square.stack.3d.up")
                HStack(spacing: 8) {
                    Text("Scene")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 52, alignment: .leading)
                    ForEach(1...5, id: \.self) { scene in
                        Button("Scene \(scene)") {
                            midi.selectScene(scene - 1)
                            midi.sendCC(StompCC.scene, scene, label: "Scene \(scene)")
                        }
                        .buttonStyle(PillButtonStyle(color: Palette.violet, filled: midi.currentScene == scene - 1, compact: true))
                    }
                }
                HStack(spacing: 8) {
                    Text("Mode")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 52, alignment: .leading)
                    Button("Patch mode") {
                        switchUnitMode(stomp: false)
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.teal, filled: !stompMode, compact: true))
                    Button("Stomp mode") {
                        switchUnitMode(stomp: true)
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.teal, filled: stompMode, compact: true))
                    Divider().frame(height: 16).overlay(Palette.stroke)
                    Button("FX chain view") {
                        midi.sendCC(StompCC.displayMode, 127, label: "Display: FX chain")
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: - FX chain

    private var fxChainCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    SectionTitle(title: "FX chain", subtitle: "Stomp mode · CC 48–59", icon: "point.3.connected.trianglepath.dotted")
                    Spacer(minLength: 0)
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
                        showPedalView = true
                    } label: { Label("Pedal view", systemImage: "rectangle.and.hand.point.up.left") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                        .help("Show the pedal from above with its footswitches and LED colours")
                }
                clickHint("Click here to switch the Stomp to Stomp mode") { switchUnitMode(stomp: true) }
                if stompMode {
                    HStack(spacing: 0) {
                        chainNode("IN")
                        ChainCableShape(isSplit: true)
                            .stroke(Color(hex: 0xA8874E).opacity(0.9), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .frame(width: 24, height: 196)
                        VStack(spacing: 12) {
                            chainRow(0..<6)
                            chainRow(6..<12)
                        }
                        ChainCableShape(isSplit: false)
                            .stroke(Color(hex: 0xA8874E).opacity(0.9), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .frame(width: 24, height: 196)
                        chainNode("OUT")
                    }
                    .frame(maxWidth: .infinity)
                    HStack(spacing: 12) {
                        Text("Chain A on top, chain B below. 1 is the first slot, 6 the last. Names come from the current patch.")
                        Spacer(minLength: 0)
                        Text("Signal flow →")
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.85))
                    Text("Click a slot to open its pedal window: effect history, color, and its parameters. ON/OFF comes from the patch scene you pick above, and from the footswitch in the pedal window.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.8))
                } else {
                    Text("The Stomp is in Patch mode. Click here, or press Stomp mode above, to see the FX chain.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .onTapGesture { switchUnitMode(stomp: true) }
                }
            }
        }
    }

    // IN / OUT node: small hexagon with its name, like on the Stomp screen.
    private func chainNode(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .heavy, design: .monospaced))
            .foregroundStyle(Palette.text.opacity(0.92))
            .frame(width: 40, height: 36)
            .overlay(HexagonShape().stroke(Color(hex: 0x8A93A0), lineWidth: 1.5))
    }

    private func chainRow(_ range: Range<Int>) -> some View {
        HStack(spacing: 10) {
            ForEach(Array(range), id: \.self) { index in
                chainBlock(index)
            }
        }
    }

    // Block like the Stomp's FX Chain View screen (manual page 27): dark tile,
    // coloured outline, module tab top-left, white module icon. The outline
    // colour and the icon brightness show ON/OFF. The name sits below the tile.
    private func chainBlock(_ index: Int) -> some View {
        let slotName = (index < 6 ? "A" : "B") + "\(index % 6 + 1)"
        let on = midi.slotStates.indices.contains(index) ? midi.slotStates[index] : false
        let effect = midi.slotNames.indices.contains(index) ? midi.slotNames[index] : nil
        let code = midi.slotCodes.indices.contains(index) ? midi.slotCodes[index] : nil
        let model = code.flatMap { StompEffectLibrary.effect(code: $0) }
        // A NAM slot: category 0x10, code 0x10000000 + NAM slot (0...29).
        let namSlot: Int? = code.flatMap { ($0 & 0xFFFFFF00) == 0x10000000 ? Int($0 & 0xFF) : nil }
        let empty = model == nil && namSlot == nil
        let moduleName: String? = namSlot != nil ? "NAM" : model?.module
        let kind = PedalKind.of(module: moduleName, group: model?.group, name: model?.name ?? effect)
        let title: String = {
            if let namSlot {
                let stored = (namSlot < midi.namSlots.count) ? midi.namSlots[namSlot] : ""
                return stored.isEmpty ? "NAM Slot \(namSlot + 1)" : stored
            }
            return effect ?? ""
        }()
        return Button {
            if empty {
                // An empty slot has no pedal window: pick a pedal for it.
                replacingSlot = EffectSlotSheet(id: index)
            } else {
                editingSlot = EffectSlotSheet(id: index)
            }
        } label: {
            VStack(spacing: 3) {
                Text(slotName)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.muted.opacity(0.9))
                FxChainTile(module: PedalTheme.shortModule(moduleName), kind: kind,
                            color: PedalTheme.chainColor(forModule: moduleName),
                            on: on, empty: empty, tile: 62)
                    .overlay(alignment: .topTrailing) {
                        if let fs = footswitch(forSlot: index) {
                            Text("FS \(fs + 1)")
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color.black.opacity(0.85))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Palette.accent))
                        }
                    }
                Text(empty ? "Empty" : title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(empty ? Palette.muted.opacity(0.7) : Palette.text.opacity(on ? 0.95 : 0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(ChainTileButtonStyle())
        .contextMenu {
            if empty {
                Button {
                    replacingSlot = EffectSlotSheet(id: index)
                } label: {
                    Label("Pick a pedal for this slot…", systemImage: "plus.circle")
                }
                Divider()
            }
            if !empty {
                Text("\(slotName) · \(effect ?? "Effect")")
                Divider()
                Button {
                    replacingSlot = EffectSlotSheet(id: index)
                } label: {
                    Label("Pick a new pedal…", systemImage: "arrow.left.arrow.right")
                }
                Divider()
                if let stompFS = stompFootswitch(forSlot: index) {
                    // The Stomp's own footswitch already does this slot: no
                    // Control footswitch gets the same function again.
                    Text("Stomp FS \(stompFS + 1) already turns \(slotName) on and off")
                } else {
                    ForEach(0..<4, id: \.self) { fs in
                        Button {
                            control.assignFootswitch(fs, toSlot: index)
                        } label: {
                            Text(footswitch(forSlot: index) == fs ? "FS \(fs + 1) ✓" : "Assign to FS \(fs + 1)")
                        }
                    }
                    if let fs = footswitch(forSlot: index) {
                        Divider()
                        Button("Remove from FS \(fs + 1)") {
                            control.clearFootswitch(fs)
                        }
                    }
                }
            }
            if !empty { Divider() }
            Menu {
                ForEach(0..<30, id: \.self) { namSlot in
                    Button {
                        _ = midi.replaceSlotWithNam(slot: index, namSlot: namSlot)
                    } label: {
                        let stored = namSlot < midi.namSlots.count ? midi.namSlots[namSlot] : ""
                        Text(stored.isEmpty ? "NAM Slot \(namSlot + 1)" : "NAM Slot \(namSlot + 1) · \(stored)")
                    }
                }
            } label: {
                Label("Put NAM slot here", systemImage: "waveform")
            }
        }
        .help(empty && namSlot == nil ? "\(slotName): empty slot. Click to pick a pedal for this slot. Right-click to put a NAM slot here." : "\(slotName) \(moduleName ?? "") · \(title) · \(on ? "ON" : "OFF"). Click to open the pedal window. Right-click to pick a new pedal, put a NAM slot here, or assign it to an Ampero Control footswitch.")
    }

    // MARK: - NAM slots

    private var namCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "NAM slots", subtitle: "30 model slots on the Stomp", icon: "waveform")
                Text("Put a NAM slot into an FX slot of the current patch to hear it. Right-click any slot in the FX chain and pick Put NAM slot here, or open the NAM slot list to rename or delete a slot.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button {
                        showNamSlots = true
                    } label: { Label("Open NAM slots…", systemImage: "waveform") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                        .help("List the 30 NAM slots. Put one into an FX slot, rename it, or delete it.")
                    Button("Read slot list") { midi.requestNamList() }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(!connected || midi.namUploading)
                    if midi.namUploading { ProgressView().controlSize(.small) }
                    Spacer(minLength: 0)
                    if midi.namListKnown {
                        let used = midi.namSlots.filter { !$0.isEmpty }.count
                        Text("\(used) of 30 slots hold a model")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                    }
                }
            }
        }
    }

    // MARK: - Looper

    private var looperCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    SectionTitle(title: "Looper", subtitle: "CC 62–72", icon: "repeat")
                    Tag(text: midi.looperPhase.rawValue.uppercased(), color: looperTagColor)
                    Spacer(minLength: 0)
                    Button {
                        midi.sendCC(StompCC.looperUndo, 127, label: "Looper undo / redo")
                    } label: { Label("Undo / Redo", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(PillButtonStyle(color: Palette.violet, filled: false, compact: true))
                        .help("Undo or redo the last overdub (CC 67 = 127). Same as FS 2 on the Stomp.")
                    Button {
                        midi.sendCC(StompCC.looperClear, 127, label: "Looper clear")
                    } label: { Label("Clear", systemImage: "trash") }
                        .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                        .help("Clear all recorded data (CC 68 = 127). On the Stomp: hold FS 3.")
                }
                openOnStompHint("Looper", cc: StompCC.looperMenu)
                looperScreen
                looperGuide
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { openOnStomp(StompCC.looperMenu, name: "Looper") }
    }

    /// The looper screen of the Stomp, laid out as in the manual: the progress
    /// bar on top (red while recording or overdubbing, green while playing),
    /// REC LEVEL and LOOP LEVEL, the Drum / Reverse / ½ Speed indicators, the
    /// patch, and page 2 with PRE/POST and CHAIN.
    private var looperScreen: some View {
        let color = looperTagColor
        let active = midi.looperPhase != .stopped
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(midi.looperPhase.rawValue)
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(color)
                    Spacer(minLength: 8)
                    Text(looperPatchTitle)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.text.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Capsule()
                    .fill(color.opacity(active ? 0.95 : 0.18))
                    .frame(height: 6)
            }
            .help("On the Stomp the progress bar is red while it records or overdubs, and green while the loop plays.")
            HStack(alignment: .top, spacing: 16) {
                looperLevel("REC LEVEL", value: $recLevel, controller: StompCC.looperRecLevel)
                looperLevel("LOOP LEVEL", value: $loopLevel, controller: StompCC.looperLoopLevel)
            }
            HStack(spacing: 8) {
                looperLamp("Drum", on: drumPlaying) {
                    drumPlaying.toggle()
                    midi.sendCC(StompCC.drumPlay, drumPlaying ? 127 : 0, label: "Drum \(drumPlaying ? "play" : "stop")")
                }
                looperLamp("Reverse", on: reverse) {
                    reverse.toggle()
                    midi.sendCC(StompCC.looperReverse, reverse ? 0 : 127, label: "Looper \(reverse ? "reverse" : "forward")")
                }
                looperLamp("½ Speed", on: halfSpeed) {
                    halfSpeed.toggle()
                    midi.sendCC(StompCC.looperSpeed, halfSpeed ? 0 : 127, label: "Looper \(halfSpeed ? "half speed" : "normal speed")")
                }
                Spacer(minLength: 0)
            }
            // Page 2 of the looper screen on the Stomp.
            HStack(spacing: 16) {
                looperChoice("PRE/POST", options: ["Pre", "Post"], selected: looperPre ? 0 : 1) { index in
                    let on = index == 0
                    looperPre = on
                    midi.sendCC(StompCC.looperPrePost, on ? 127 : 0, label: "Looper \(on ? "pre" : "post")")
                }
                looperChoice("CHAIN", options: ["A", "B"], selected: looperChainB ? 1 : 0) { index in
                    let b = index == 1
                    looperChainB = b
                    midi.sendCC(StompCC.looperChain, b ? 127 : 0, label: "Looper chain \(b ? "B" : "A")")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    /// Current patch as on the Stomp screen: "P00-1 Sweet Dream".
    private var looperPatchTitle: String {
        let name = midi.currentPresetName.isEmpty ? "name not read" : midi.currentPresetName
        if let number = midi.currentPresetNumber {
            return String(format: "P%02d-%d", number / 3, number % 3 + 1) + " " + name
        }
        return name
    }

    /// A looper level (REC LEVEL, LOOP LEVEL) with its value beside it.
    private func looperLevel(_ title: String, value: Binding<Int>, controller: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(Palette.muted)
                Spacer(minLength: 4)
                Text("\(value.wrappedValue)")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Palette.text)
            }
            Slider(value: Binding(
                get: { Double(value.wrappedValue) },
                set: { newValue in
                    let v = Int(newValue.rounded())
                    if v != value.wrappedValue {
                        value.wrappedValue = v
                        midi.sendCC(controller, v, label: "\(title) \(v)")
                    }
                }
            ), in: 0...100)
            .tint(Palette.accent)
        }
        .frame(maxWidth: .infinity)
    }

    /// A function indicator on the looper screen (Drum, Reverse, ½ Speed): lit
    /// is on, grey is off. A click switches it on the Stomp.
    private func looperLamp(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(on ? Palette.accent : Color.white.opacity(0.18))
                    .frame(width: 8, height: 8)
                    .shadow(color: Palette.accent.opacity(on ? 0.8 : 0), radius: 4)
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(on ? Palette.text : Palette.muted)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(on ? Palette.accent.opacity(0.14) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(on ? Palette.accent.opacity(0.5) : Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(title): \(on ? "on" : "off"). Click to switch it on the Stomp.")
    }

    /// A two-way choice of looper page 2 (PRE/POST, CHAIN A/B).
    private func looperChoice(_ title: String, options: [String], selected: Int, action: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .foregroundStyle(Palette.muted)
            Picker(title, selection: Binding(get: { selected }, set: { if $0 != selected { action($0) } })) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index]).tag(index)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 104)
        }
    }

    // MARK: - Open a card's page on the Stomp

    /// A click on the free space of a card opens the matching page on the Stomp:
    /// Looper (CC 62 = 127), Drum machine (CC 36 = 127), Tuner (CC 60 = 127).
    /// Buttons, sliders and pickers in the card keep their own clicks.
    private func openOnStomp(_ cc: Int, name: String) {
        midi.sendCC(cc, 127, label: "Open \(name) on the Stomp")
    }

    private func openOnStompHint(_ name: String, cc: Int, also: (() -> Void)? = nil) -> some View {
        clickHint("Click the card to open the \(name) on the Stomp") {
            also?()
            openOnStomp(cc, name: name)
        }
    }

    /// Small hint line under a card title: "Click here to …". The line itself
    /// takes the click, so the buttons and right-click menus inside the card
    /// keep their own clicks.
    private func clickHint(_ text: String, action: (() -> Void)? = nil) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "hand.tap")
                .font(.system(size: 9, weight: .bold))
            Text(text)
                .font(.system(size: 9, weight: .medium))
        }
        .foregroundStyle(Palette.muted.opacity(0.85))
        .contentShape(Rectangle())
        .onTapGesture { action?() }
        .help(action == nil ? "" : "\(text).")
    }

    /// Switch the Stomp to Patch mode (false) or Stomp mode (true): CC 28 = 0 / 127.
    private func switchUnitMode(stomp: Bool) {
        stompMode = stomp
        midi.sendCC(StompCC.unitMode, stomp ? 127 : 0, label: stomp ? "Unit mode: Stomp" : "Unit mode: Patch")
    }

    private var looperTagColor: Color {
        switch midi.looperPhase {
        case .stopped: return Palette.muted
        case .recording: return Palette.red
        case .playing: return Palette.green
        case .overdubbing: return Palette.violet
        }
    }

    /// Footswitch layout of the Stomp in the looper. The Ampero II Stomp manual
    /// gives these defaults: FS 1 = Rec/Play, FS 2 = Undo/Redo, FS 3 = Stop/Clear.
    private struct LooperSwitchInfo {
        let code: UInt8      // Stomp footswitch function code
        let title: String
        let hint: String
        let color: Color
    }

    private func looperSwitchInfo(_ fs: Int) -> LooperSwitchInfo {
        let recPlay = LooperSwitchInfo(code: 42, title: "REC / PLAY / DUB", hint: "Tap: record, play, overdub", color: Palette.red)
        let stopClear = LooperSwitchInfo(code: 43, title: "STOP / CLEAR", hint: "Tap: stop · Hold: clear", color: Color(red: 0.80, green: 0.83, blue: 0.90))
        let undoRedo = LooperSwitchInfo(code: 47, title: "UNDO / REDO", hint: "Tap: undo or redo the last overdub", color: Palette.violet)
        let defaults = [recPlay, undoRedo, stopClear]
        guard midi.footswitchClick.indices.contains(fs) else { return defaults[fs] }
        switch midi.footswitchClick[fs] {
        case 42: return recPlay
        case 43: return stopClear
        case 44: return LooperSwitchInfo(code: 44, title: "1/2 SPEED", hint: "Tap: half speed on / off", color: Palette.accent)
        case 45: return LooperSwitchInfo(code: 45, title: "REVERSE", hint: "Tap: reverse on / off", color: Palette.accent)
        case 46: return LooperSwitchInfo(code: 46, title: "FX", hint: "Tap: ½ speed · Hold: reverse", color: Palette.accent)
        case 47: return undoRedo
        case 48: return LooperSwitchInfo(code: 48, title: "DRUM", hint: "Tap: drum play / stop", color: Palette.accent)
        case 49: return LooperSwitchInfo(code: 49, title: "EXIT", hint: "Tap: back to the pedal screen", color: Palette.accent)
        default: return defaults[fs]
        }
    }

    /// Tap a looper footswitch of the Stomp from the app. A click is one tap;
    /// the Hold function of a switch (clear, reverse) stays on the pedal.
    private func pressLooperFS(_ fs: Int) {
        switch looperSwitchInfo(fs).code {
        case 42:
            // REC / PLAY / DUB: the next step of the loop.
            switch midi.looperPhase {
            case .stopped, .playing: midi.sendCC(StompCC.looperRec, 127, label: "Looper rec / dub")
            case .recording, .overdubbing: midi.sendCC(StompCC.looperPlay, 127, label: "Looper play")
            }
        case 43:
            midi.sendCC(StompCC.looperPlay, 0, label: "Looper stop")
        case 44, 46:
            halfSpeed.toggle()
            midi.sendCC(StompCC.looperSpeed, halfSpeed ? 0 : 127, label: "Looper \(halfSpeed ? "half speed" : "normal speed")")
        case 45:
            reverse.toggle()
            midi.sendCC(StompCC.looperReverse, reverse ? 0 : 127, label: "Looper \(reverse ? "reverse" : "forward")")
        case 47:
            midi.sendCC(StompCC.looperUndo, 127, label: "Looper undo / redo")
        case 48:
            drumPlaying.toggle()
            midi.sendCC(StompCC.drumPlay, drumPlaying ? 127 : 0, label: "Drum \(drumPlaying ? "play" : "stop")")
        default:
            break   // Exit: no MIDI message for this one
        }
    }

    /// A small Stomp with its three footswitches, so you can see which switch to
    /// push for record, play, stop, clear and undo. It sits under the tape-deck
    /// keys and says what those keys do on the pedal.
    private var looperGuide: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.muted)
                Text("FOOTSWITCHES ON THE STOMP")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                Text("Hold FS 2 to open the looper")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { fs in
                    looperSwitchTile(fs)
                }
            }
            Text("Click a footswitch tile to tap that footswitch on the Stomp. On the Looper screen: Drum, Reverse and ½ Speed lights show on or off, and PRE/POST and CHAIN sit on page 2. Start the drums before you record, so they lock to the loop. Tap Back on the screen to leave the looper; the loop keeps playing. Right-click a footswitch tile to send its looper key from the Ampero Control.")
                .font(.system(size: 9))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    private func looperSwitchTile(_ fs: Int) -> some View {
        let info = looperSwitchInfo(fs)
        return Button {
            pressLooperFS(fs)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(info.color.opacity(0.18))
                    Circle()
                        .stroke(info.color.opacity(0.8), lineWidth: 2)
                    Circle()
                        .fill(info.color.opacity(0.85))
                        .frame(width: 12, height: 12)
                }
                .frame(width: 32, height: 32)
                .shadow(color: info.color.opacity(0.5), radius: 6)
                Text("FS \(fs + 1)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                Text(info.title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(info.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(info.hint)
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(info.color.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(info.color.opacity(0.35), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Stomp footswitch \(fs + 1): \(info.title). \(info.hint). Click to tap it.")
        .contextMenu { looperFSMenu(fs) }
    }

    /// Right-click menu of a looper footswitch tile: send that footswitch's
    /// looper key from a footswitch of the Ampero Control.
    @ViewBuilder
    private func looperFSMenu(_ fs: Int) -> some View {
        let code = looperSwitchInfo(fs).code
        if code == 43 {
            looperAssignMenu("STOP · CC 64 = 0", name: "Looper STOP", cc: StompCC.looperPlay, value: 0)
        } else if code == 47 {
            EmptyView()   // Undo / Redo: not one of the Control looper keys
        } else {
            looperAssignMenu("REC / DUB · CC 63 = 127", name: "Looper REC / DUB", cc: StompCC.looperRec, value: 127)
            looperAssignMenu("PLAY · CC 64 = 127", name: "Looper PLAY", cc: StompCC.looperPlay, value: 127)
        }
    }

    /// Submenu: give one Stomp message to a footswitch of the Ampero Control.
    @ViewBuilder
    private func looperAssignMenu(_ title: String, name: String, cc: Int, value: Int) -> some View {
        let current = (0..<4).first { fs in
            guard let sent = control.stompCC(ofFootswitch: fs) else { return false }
            return sent.cc == cc && sent.value == value
        }
        Menu(title) {
            ForEach(0..<4, id: \.self) { index in
                Button {
                    control.assignFootswitch(index, cc: cc, value: value, name: name)
                } label: {
                    Text(current == index ? "Footswitch \(index + 1) ✓" : "Footswitch \(index + 1)")
                }
            }
            if let current {
                Divider()
                Button("Remove from footswitch \(current + 1)") {
                    control.clearFootswitch(current)
                }
            }
        }
    }

    // MARK: - Tuning and utility

    private var tuningCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Tuning & utility", icon: "tuningfork")
                openOnStompHint("tuner", cc: StompCC.tuner)
                HStack(spacing: 8) {
                    Button {
                        let turnOn = !midi.isTunerOn
                        midi.sendCC(StompCC.tuner, turnOn ? 127 : 0, label: turnOn ? "Tuner on" : "Tuner off")
                    } label: { Label(midi.isTunerOn ? "Tuner on" : "Tuner", systemImage: "tuningfork") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: midi.isTunerOn, compact: true))
                    Button {
                        midi.sendCC(StompCC.tapTempo, 127, label: "Tap tempo")
                    } label: { Label("Tap tempo", systemImage: "hand.tap") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, compact: true))
                    Button {
                        bypassEngaged.toggle()
                        midi.sendCC(StompCC.engage, bypassEngaged ? 2 : 0, label: bypassEngaged ? "Engage" : "Analog bypass")
                    } label: { Label(bypassEngaged ? "Engaged" : "Bypassed", systemImage: "power") }
                        .buttonStyle(PillButtonStyle(color: bypassEngaged ? Palette.green : Palette.red, filled: false, compact: true))
                    Button {
                        midi.sendCC(StompCC.engage, 1, label: "DSP bypass")
                    } label: { Label("DSP bypass", systemImage: "speaker.slash") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                }
                HStack(spacing: 10) {
                    Text("Tempo")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Slider(value: Binding(
                        get: { Double(tempo) },
                        set: { tempo = min(max(Int($0.rounded()), 40), 300) }
                    ), in: 40...300, step: 1)
                    .tint(Palette.accent)
                    Text("\(tempo) BPM")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .frame(width: 68, alignment: .trailing)
                    Button("Set") {
                        midi.sendStompTempo(bpm: tempo)
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                }
                HStack(spacing: 10) {
                    Text("Patch vol")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Slider(value: Binding(
                        get: { Double(patchVolume) },
                        set: { newValue in
                            let v = Int(newValue.rounded())
                            if v != patchVolume {
                                patchVolume = v
                                midi.sendCC(StompCC.patchVolume, v, label: "Patch volume \(v)")
                            }
                        }
                    ), in: 0...100)
                    .tint(Palette.accent)
                    Text("\(patchVolume)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { openOnStomp(StompCC.tuner, name: "tuner") }
    }

    // MARK: - Drum machine

    private var drumCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Drum machine", subtitle: "CC 36–39", icon: "metronome")
                openOnStompHint("drum machine", cc: StompCC.drumMenu) { drumOpen = true }
                HStack(spacing: 8) {
                    Button {
                        drumOpen.toggle()
                        midi.sendCC(StompCC.drumMenu, drumOpen ? 127 : 0, label: "Drum menu \(drumOpen ? "on" : "off")")
                    } label: { Label(drumOpen ? "Menu on" : "Menu off", systemImage: "rectangle") }
                        .buttonStyle(PillButtonStyle(color: Palette.violet, filled: false, compact: true))
                    Button {
                        drumPlaying.toggle()
                        midi.sendCC(StompCC.drumPlay, drumPlaying ? 127 : 0, label: "Drum \(drumPlaying ? "play" : "stop")")
                    } label: { Label(drumPlaying ? "Stop" : "Play", systemImage: drumPlaying ? "stop.fill" : "play.fill") }
                        .buttonStyle(PillButtonStyle(color: Palette.green, filled: false, compact: true))
                    Spacer()
                }
                HStack(spacing: 10) {
                    Text("Rhythm")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Picker("Rhythm", selection: Binding(
                        get: { drumRhythm },
                        set: { newValue in
                            guard newValue != drumRhythm else { return }
                            drumRhythm = newValue
                            midi.sendCC(StompCC.drumRhythm, newValue, label: "Drum rhythm \(StompDrumRhythm.label(newValue))")
                        }
                    )) {
                        ForEach(StompDrumRhythm.genres, id: \.self) { genre in
                            Section(genre) {
                                ForEach(StompDrumRhythm.rhythms(in: genre)) { rhythm in
                                    Text(rhythm.menuTitle).tag(rhythm.id)
                                }
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 260, alignment: .leading)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 10) {
                    Text("Volume")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Slider(value: Binding(
                        get: { Double(drumVolume) },
                        set: { newValue in
                            let v = Int(newValue.rounded())
                            if v != drumVolume {
                                drumVolume = v
                                midi.sendCC(StompCC.drumVolume, v, label: "Drum volume \(v)")
                            }
                        }
                    ), in: 0...100)
                    .tint(Palette.violet)
                    Text("\(drumVolume)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .frame(width: 26, alignment: .trailing)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            drumOpen = true
            openOnStomp(StompCC.drumMenu, name: "drum machine")
        }
    }

    private func sendControl(_ controller: Int, label: String) {
        midi.sendCC(controller, 127, label: label)
    }

    // MARK: - Ampero II Stomp footswitches (FS 1–3)

    /// The three footswitches of the Stomp itself, drawn like the Ampero Control
    /// picture: the switch number, an LED in the colour of its function or FX
    /// (lit when it is on), and what the switch does in this patch. Click a
    /// switch to step on it.
    private var stompFootswitchCard: some View {
        let infos = PedalTheme.footswitches(from: midi)
        let flash = stompSwitchFlash()
        return Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "Ampero II Stomp footswitches", subtitle: "What FS 1–3 do in this patch", icon: "3.circle")
                VStack(spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("AMPERO II STOMP")
                            .font(.system(size: 10, weight: .heavy))
                            .tracking(1.6)
                            .foregroundStyle(Palette.text.opacity(0.8))
                        Spacer(minLength: 8)
                        Text("\(looperPatchTitle) · 3 footswitches")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { fs in
                            stompSwitchTile(fs, info: infos[fs], flash: flash == fs)
                        }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.22)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                Text("Click a footswitch to step on it: it sends the same MIDI message to the Stomp as the real switch. Right-click a footswitch to pick what it does in this patch (an effect slot, Tap tempo, Tuner, Looper, a scene and more); the pick is a preview until Save patch. The LED lights in the colour of its function or effect module, for example red for DRV/DLY, green for MOD/PRE AMP, yellow for CAB/RVB, white for scenes.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stompSwitchTile(_ fs: Int, info: PedalFootswitchInfo, flash: Bool) -> some View {
        let on = info.lit
        let color = info.color
        let isSlot: Bool = {
            switch info.action {
            case .slot, .slots: return true
            default: return false
            }
        }()
        let title = isSlot ? "\(info.title) · \(on ? "ON" : "OFF")" : info.title
        return Button {
            PedalTheme.press(info.action, midi: midi)
        } label: {
            VStack(spacing: 4) {
                Text("\(fs + 1)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                ZStack {
                    Circle()
                        .fill(on ? color.opacity(0.30) : Color.white.opacity(0.06))
                    Circle()
                        .stroke(flash ? Palette.accent : (on ? color : Color.white.opacity(0.16)),
                                lineWidth: flash ? 2 : (on ? 1.5 : 1))
                    Circle()
                        .fill(on ? color : Color.white.opacity(0.14))
                        .frame(width: 12, height: 12)
                }
                .frame(width: 34, height: 34)
                .shadow(color: color.opacity(on ? 0.75 : 0), radius: 7)
                Text(title)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(on ? color : Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(info.detail)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(on ? Palette.text : Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(on ? color.opacity(0.14) : Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(flash ? Palette.accent.opacity(0.8) : (on ? color.opacity(0.6) : Palette.stroke),
                        lineWidth: flash ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { StompFSMenu(midi: midi, fs: fs) }
        .help("FS \(fs + 1): \(info.title) · \(info.detail). Click to step on it. Right-click to pick what this switch does in this patch.")
    }

    /// The Stomp footswitch (0...2) that the last MIDI message from outside the
    /// app belongs to, for the flash on its tile. nil = no message matches.
    private func stompSwitchFlash() -> Int? {
        let message = midi.lastInputMessage
        guard message.count >= 3, message[0] & 0xF0 == 0xB0,
              Date().timeIntervalSince(midi.lastInputDate) < 1.5 else { return nil }
        let cc = Int(message[1])
        let value = Int(message[2])
        let infos = PedalTheme.footswitches(from: midi)
        for (fs, info) in infos.enumerated() {
            let hit: Bool
            switch info.action {
            case .slot(let slot): hit = cc == StompCC.slotBase + slot
            case .slots(let list): hit = list.contains { cc == StompCC.slotBase + $0 }
            case .scene(let number): hit = cc == StompCC.scene && value == number
            case .tap: hit = cc == StompCC.tapTempo
            case .tuner: hit = cc == StompCC.tuner
            case .looper: hit = cc == StompCC.looperMenu
            case .patchUp: hit = cc == StompCC.patchUp
            case .patchDown: hit = cc == StompCC.patchDown
            case .bankUp: hit = cc == StompCC.bankUp
            case .bankDown: hit = cc == StompCC.bankDown
            case .patchInBank, .none: hit = false
            }
            if hit { return fs }
        }
        return nil
    }

    // MARK: - Ampero Control → Stomp

    private enum ControlTarget: Equatable {
        case footswitch(Int)
        case bankDown
        case bankUp
    }

    private var controlCardHiddenBar: some View {
        Panel(padding: 12) {
            HStack(spacing: 10) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Text("The Ampero Control picture is hidden.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Spacer(minLength: 8)
                Button {
                    showControlCard = true
                } label: { Label("Show Ampero Control picture", systemImage: "eye") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
            }
            controlSyncRow
        }
    }

    /// Push the bank on the Ampero Control page to the Control over Bluetooth.
    /// The Control then sends these messages to the Stomp, over its MIDI jack or
    /// over Bluetooth (the route each switch already uses).
    private var controlSyncRow: some View {
        let bankName = control.bank.name.isEmpty ? "No name" : control.bank.name
        let hint: String = {
            if let notice = control.notice, !notice.isEmpty { return notice }
            return control.isConnected
                ? "Bluetooth ready. Push the bank to store these switches on the Control."
                : "Not connected to the Ampero Control. Use Scan Bluetooth on the Ampero Control page."
        }()
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                Text("Bank \(control.selectedBankIndex + 1) · \(bankName)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                if control.isBusy { ProgressView().controlSize(.small) }
                Button {
                    control.confirmWriteSelectedBank()
                } label: { Label("Push to Ampero Control", systemImage: "arrow.up.circle.fill") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, compact: true))
                    .disabled(!control.isConnected || control.isBusy)
                    .help(control.isConnected
                          ? "Write bank \(control.selectedBankIndex + 1) to the Ampero Control over Bluetooth. The Control then sends these messages to the Stomp."
                          : "Connect to the Ampero Control on the Ampero Control page first (Scan Bluetooth).")
            }
            Text(hint)
                .font(.system(size: 9))
                .foregroundStyle(control.noticeIsError ? Palette.red : Palette.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    /// The saved banks the bank picker lists, plus the bank that is open.
    private var controlBankChoices: [Int] {
        Array(Set(control.savedBankIndices + [control.selectedBankIndex])).sorted()
    }

    private var controlToStompCard: some View {
        let event = lastControlEvent
        let target = controlTarget(for: event)
        return Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    SectionTitle(title: "Ampero Control",
                                 subtitle: "Footswitch plan for this patch",
                                 icon: "point.3.connected.trianglepath.dotted")
                    Spacer(minLength: 0)
                    // Pick the Control bank to program. The picture below, the
                    // right-click picks and Push to Ampero Control use this bank.
                    let bankName = control.bank.name.isEmpty ? "No name" : control.bank.name
                    Menu {
                        ForEach(controlBankChoices, id: \.self) { index in
                            let saved = control.savedBank(index)?.name ?? ""
                            let title = index == control.selectedBankIndex ? control.bank.name : saved
                            let shown = title.isEmpty ? "No name" : title
                            let suffix = index == control.selectedBankIndex ? " ✓" : ""
                            Button("Bank \(index + 1) · \(shown)\(suffix)") {
                                control.selectBank(index)
                            }
                        }
                        Divider()
                        Menu("Other bank (1–100)") {
                            ForEach(0..<100, id: \.self) { index in
                                Button("Bank \(index + 1)") { control.selectBank(index) }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text("BANK \(control.selectedBankIndex + 1) · \(bankName)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.panelRaised))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Pick the Ampero Control bank to program. The picture below shows this bank, and the right-click picks and Push to Ampero Control write to it. The Ampero Control page shows the same bank.")
                    Button {
                        showControlCard = false
                    } label: { Label("Hide", systemImage: "eye.slash") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .help("Remove the Ampero Control picture. A Show button stays in its place.")
                }
                controlDeviceView(target: target)
                HStack(spacing: 8) {
                    StatusDot(color: bridge.isConnected ? Palette.green : Palette.muted.opacity(0.5))
                    Text(bridge.isConnected
                         ? "Bluetooth MIDI · \(bridge.connectedName)"
                         : "Bluetooth MIDI not connected")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(bridge.isConnected ? Palette.green : Palette.muted)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(lastControlLine(event))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(event == nil ? Palette.muted : Palette.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                controlSyncRow
                Text("Right-click an effect in the FX chain or a looper key (REC, PLAY, DUB, STOP) to give it to footswitch 1–4. The switch then sends the Stomp's CC for that effect or key. Right-click a footswitch tile above to give it any message the Control can send: an effect slot, a looper key, the drum machine, a patch, a Stomp function or a free MIDI message. Push the bank to the Ampero Control to store it on the pedal.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Footswitch (0...3) on the Control that turns this slot on and off, if any.
    private func footswitch(forSlot slot: Int) -> Int? {
        (0..<4).first { control.slot(ofFootswitch: $0) == slot }
    }

    /// The Ampero Control drawn in the app style: a simple box with the four
    /// footswitches, the small screen and the two BANK labels. The switch (or
    /// BANK label) of the last message lights up.
    private func controlDeviceView(target: ControlTarget?) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("AMPERO CONTROL")
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(Palette.text.opacity(0.8))
                Spacer(minLength: 8)
                // Name of the bank being programmed on the bank picker above.
                // setBankName saves the name to the bank at once (app and disk).
                TextField("Bank name", text: Binding(
                    get: { control.bank.name },
                    set: { control.setBankName($0) }
                ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 130)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                    .help("Name of bank \(control.selectedBankIndex + 1) on the Ampero Control. Push to Ampero Control stores the name and the switches on the pedal.")
                Text("· 4 footswitches")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .fixedSize()
            }
            HStack(spacing: 8) {
                controlSwitch(0, target: target)
                controlBankLabel("BANK", "chevron.down", lit: target == .bankDown)
                controlSwitch(1, target: target)
                controlScreen
                controlSwitch(2, target: target)
                controlBankLabel("BANK", "chevron.up", lit: target == .bankUp)
                controlSwitch(3, target: target)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    /// What a Control footswitch does now, for its tile on the Ampero Control picture.
    private struct ControlSwitchInfo {
        let title: String       // "A1 · ON", "REC/DUB", "Ch 1", "P03-2"
        let detail: String      // "Custom Gate", "Recording", "CC 20 = 127"
        let color: Color        // LED colour: the Stomp's colour for the FX module
        let lit: Bool           // LED on
        let assigned: Bool
        let help: String
    }

    /// One footswitch of the Control: a round LED switch with its number, and
    /// below it what the switch does now: the FX and ON/OFF (the LED lights in
    /// the colour the Stomp shows for that FX), the looper key and what the
    /// looper is doing, or the MIDI channel and message it sends.
    private func controlSwitch(_ index: Int, target: ControlTarget?) -> some View {
        let info = controlSwitchInfo(index)
        let flash = target == .footswitch(index)
        return Button {
            pressControlFS(index)
        } label: {
            VStack(spacing: 4) {
            Text("\(index + 1)")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.muted)
            ZStack {
                Circle()
                    .fill(info.lit ? info.color.opacity(0.30) : Color.white.opacity(0.06))
                Circle()
                    .stroke(flash ? Palette.accent : (info.lit ? info.color : Color.white.opacity(0.16)),
                            lineWidth: flash ? 2 : (info.lit ? 1.5 : 1))
                Circle()
                    .fill(info.lit ? info.color : Color.white.opacity(0.14))
                    .frame(width: 12, height: 12)
            }
            .frame(width: 34, height: 34)
            .shadow(color: info.color.opacity(info.lit ? 0.75 : 0), radius: 7)
            Text(info.title)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(info.lit ? info.color : (info.assigned ? Palette.text : Palette.muted.opacity(0.75)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(info.detail)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(info.lit ? Palette.text : Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(info.lit ? info.color.opacity(0.14) : Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(flash ? Palette.accent.opacity(0.8) : (info.lit ? info.color.opacity(0.6) : Palette.stroke),
                        lineWidth: flash ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { ControlFSMenu(control: control, midi: midi, fs: index, bankIndex: control.bank.index) }
        .help(info.help + " Click to step on it. Right-click to pick any message for this switch.")
    }

    /// The Stomp footswitch (0...2) that already turns slot `slot` on and off
    /// in this patch, if any: then no Control footswitch gets the same slot.
    private func stompFootswitch(forSlot slot: Int) -> Int? {
        StompPatchMatch.stompFootswitch(forSlot: slot, in: midi)
    }

    /// Step on a footswitch of the Ampero Control: send the messages it sends,
    /// the same way the app forwards them when the Control sends them itself.
    private func pressControlFS(_ index: Int) {
        let messages = control.tapMessages(index)
        if messages.isEmpty {
            control.notice = "Footswitch \(index + 1) has no message in this bank."
            control.noticeIsError = false
        }
        for message in messages { _ = midi.forwardFromControl(message) }
    }

    private func controlSwitchInfo(_ index: Int) -> ControlSwitchInfo {
        if let slot = control.slot(ofFootswitch: index) {
            let label = AmperoControlBLE.slotLabel(slot)
            let empty = !(midi.slotCodes.indices.contains(slot) && midi.slotCodes[slot] != nil)
            if empty {
                return ControlSwitchInfo(title: "\(label) · empty", detail: "no pedal here", color: Palette.muted, lit: false, assigned: true,
                                         help: "Footswitch \(index + 1) turns \(label) on and off. \(label) is empty in this patch.")
            }
            let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
            let module = midi.slotCodes[slot].flatMap { StompEffectLibrary.effect(code: $0)?.module }
            let on = midi.slotStates.indices.contains(slot) && midi.slotStates[slot]
            return ControlSwitchInfo(title: "\(label) · \(on ? "ON" : "OFF")", detail: name.isEmpty ? "effect" : name,
                                     color: PedalTheme.color(forModule: module), lit: on, assigned: true,
                                     help: "Footswitch \(index + 1) turns \(label) \(name) on and off. It is \(on ? "on" : "off") in this scene. The LED is \(on ? "lit in the colour the Stomp shows for \(module ?? "this FX")" : "off").")
        }
        if let key = control.looperKey(ofFootswitch: index) {
            let phase = midi.looperPhase
            let active = phase != .stopped
            let lit = key == .stop ? !active : active
            return ControlSwitchInfo(title: key.short, detail: "Looper · \(phase.rawValue)", color: PedalTheme.yellow, lit: lit, assigned: true,
                                     help: "Footswitch \(index + 1) sends the Stomp \(key.title) (CC \(key.cc) = \(key.value)). Looper now: \(phase.rawValue.lowercased()).")
        }
        if let patch = control.patch(ofFootswitch: index) {
            let label = String(format: "P%02d-%d", patch / 3, patch % 3 + 1)
            let lit = midi.currentPresetNumber == patch
            return ControlSwitchInfo(title: label, detail: lit ? "current patch" : "loads patch", color: PedalTheme.white, lit: lit, assigned: true,
                                     help: "Footswitch \(index + 1) loads patch \(label).")
        }
        if let sent = control.stompCC(ofFootswitch: index), sent.cc == StompCC.drumRhythm {
            return ControlSwitchInfo(title: "RHYTHM", detail: "drum \(sent.value) · \(StompDrumRhythm.label(sent.value))", color: PedalTheme.yellow, lit: false, assigned: true,
                                     help: "Footswitch \(index + 1) selects drum rhythm \(sent.value) (CC 38 = \(sent.value)).")
        }
        let switches = control.bank.footswitches
        if switches.indices.contains(index), let first = (switches[index].groupA + switches[index].groupB).first {
            let all = switches[index].groupA + switches[index].groupB
            let channel = first.channel >= 16 ? "Omni" : "Ch \(first.channel + 1)"
            let toggle = all.count >= 2 && first.type == .controlChange && all[1].type == .controlChange
                && all[1].data1 == first.data1 && first.data2 == 127 && all[1].data2 == 0
            let message: String
            if toggle {
                message = "CC \(first.data1) on / off"
            } else if first.type == .controlChange, let name = StompCC.name(for: first.data1) {
                message = "\(name) = \(first.data2)"
            } else {
                message = actionText(first)
            }
            return ControlSwitchInfo(title: channel, detail: message, color: Palette.violet, lit: false, assigned: true,
                                     help: "Footswitch \(index + 1) sends \(channel) · \(actionText(first))\(all.count > 1 ? " and more" : ""). It does not switch an FX slot of the Stomp.")
        }
        return ControlSwitchInfo(title: "free", detail: "not set", color: Palette.muted, lit: false, assigned: false,
                                 help: "Footswitch \(index + 1) has no message in the bank on the Control page.")
    }

    /// The BANK ▼ / BANK ▲ label between two footswitches. It lights up on a
    /// Bank − / Bank + message.
    private func controlBankLabel(_ title: String, _ chevron: String, lit: Bool) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .tracking(0.6)
            Image(systemName: chevron)
                .font(.system(size: 9, weight: .heavy))
        }
        .foregroundStyle(lit ? Palette.violet : Palette.muted.opacity(0.85))
        .frame(width: 40)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(lit ? Palette.violet.opacity(0.18) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(lit ? Palette.violet.opacity(0.6) : Color.clear, lineWidth: 1))
    }

    /// The small screen of the Control: the bank number and the bank name, as on
    /// the pedal. It shows the bank that is open on the Ampero Control page.
    private var controlScreen: some View {
        let number = String(format: "%02d", control.selectedBankIndex + 1)
        let name = control.bank.name.isEmpty ? "Bank \(control.selectedBankIndex + 1)" : control.bank.name
        return VStack(spacing: 3) {
            Text(number)
                .font(.system(size: 19, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color(red: 0.42, green: 0.52, blue: 1.0))
                .shadow(color: Color(red: 0.42, green: 0.52, blue: 1.0).opacity(0.6), radius: 4)
            Text(name)
                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.text.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(red: 0.07, green: 0.08, blue: 0.17)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    private func actionText(_ action: MidiAction) -> String {
        switch action.type {
        case .controlChange: return "CC \(action.data1)=\(action.data2)"
        case .programChange: return "PC \(action.data1)"
        case .noteOn: return "Note \(action.data1) on"
        case .noteOff: return "Note \(action.data1) off"
        }
    }

    /// The last short message that came from outside the app: from the Control
    /// over Bluetooth, or in on the Stomp MIDI input (a Control wired to the
    /// Stomp shows up there too, because the Stomp sends it on to USB).
    private var lastControlEvent: (message: [UInt8], fromBluetooth: Bool)? {
        let bluetooth = bridge.lastMessages.first { $0.count >= 2 && $0[0] < 0xF0 }
        if let bluetooth, bridge.lastMessageDate >= midi.lastInputDate { return (bluetooth, true) }
        if !midi.lastInputMessage.isEmpty { return (midi.lastInputMessage, false) }
        if let bluetooth { return (bluetooth, true) }
        return nil
    }

    private func controlTarget(for event: (message: [UInt8], fromBluetooth: Bool)?) -> ControlTarget? {
        guard let event else { return nil }
        let message = event.message
        if let index = footswitchIndex(for: message) { return .footswitch(index) }
        if message.count >= 3, message[0] & 0xF0 == 0xB0 {
            switch Int(message[1]) {
            case StompCC.bankDown: return .bankDown
            case StompCC.bankUp: return .bankUp
            default: break
            }
        }
        return nil
    }

    /// Footswitch 1...4 of the Control bank that is loaded on the Control page
    /// sends this message. nil = no footswitch matches.
    private func footswitchIndex(for message: [UInt8]) -> Int? {
        guard message.count >= 2 else { return nil }
        let kind: MidiActionType
        switch message[0] & 0xF0 {
        case 0xB0: kind = .controlChange
        case 0xC0: kind = .programChange
        case 0x90: kind = .noteOn
        case 0x80: kind = .noteOff
        default: return nil
        }
        let channel = Int(message[0] & 0x0F)
        let data1 = Int(message[1])
        let data2 = message.count > 2 ? Int(message[2]) : 0
        let switches = control.bank.footswitches
        // Exact match first, then a CC on/off pair (the pedal sends 127 and 0).
        for exact in [true, false] {
            for (index, item) in switches.enumerated() {
                for action in item.groupA + item.groupB where action.type == kind && action.data1 == data1 {
                    guard action.channel == 16 || action.channel == channel else { continue }
                    if exact {
                        if kind == .programChange || action.data2 == data2 { return index }
                    } else if kind == .controlChange, (action.data2 == 0 || action.data2 == 127), (data2 == 0 || data2 == 127) {
                        return index
                    }
                }
            }
        }
        return nil
    }

    private func describeMessage(_ message: [UInt8]) -> (line: String, detail: String) {
        guard let status = message.first else { return ("—", "") }
        let channel = Int(status & 0x0F) + 1
        switch status & 0xF0 {
        case 0xB0 where message.count >= 3:
            let controller = Int(message[1]), value = Int(message[2])
            let name = StompCC.name(for: controller)
            return ("CC \(controller) = \(value)", (name.map { $0 + " · " } ?? "") + "channel \(channel)")
        case 0xC0 where message.count >= 2:
            let program = Int(message[1])
            let patch = program < 300 ? String(format: "P%02d-%d · ", program / 3, program % 3 + 1) : ""
            return ("PC \(program)", "Patch \(patch)channel \(channel)")
        case 0x90 where message.count >= 3:
            let note = Int(message[1]), velocity = Int(message[2])
            return (velocity == 0 ? "Note \(note) off" : "Note \(note) on", "Velocity \(velocity) · channel \(channel)")
        case 0x80 where message.count >= 3:
            return ("Note \(Int(message[1])) off", "Velocity \(Int(message[2])) · channel \(channel)")
        default:
            return (message.map { String(format: "%02X", $0) }.joined(separator: " "), "Channel \(channel)")
        }
    }

    private func lastControlLine(_ event: (message: [UInt8], fromBluetooth: Bool)?) -> String {
        guard let event else { return "No message yet" }
        let info = describeMessage(event.message)
        let short = info.detail.components(separatedBy: " · channel ").first ?? info.detail
        return info.line + (short.isEmpty ? "" : " · " + short)
    }
}

// MARK: - Button styles

struct PatchButtonStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Palette.text)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(color.opacity(configuration.isPressed ? 0.42 : 0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(color.opacity(0.5), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

/// Draws the cables from IN to the two chains (split) or from the two chains to OUT (join).
struct ChainCableShape: Shape {
    let isSplit: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let topY = rect.minY + rect.height * 0.24
        let bottomY = rect.maxY - rect.height * 0.24
        let midX = rect.midX
        if isSplit {
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: midX, y: rect.midY))
            path.addLine(to: CGPoint(x: midX, y: topY))
            path.addLine(to: CGPoint(x: rect.maxX, y: topY))
            path.move(to: CGPoint(x: midX, y: rect.midY))
            path.addLine(to: CGPoint(x: midX, y: bottomY))
            path.addLine(to: CGPoint(x: rect.maxX, y: bottomY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: topY))
            path.addLine(to: CGPoint(x: midX, y: topY))
            path.addLine(to: CGPoint(x: midX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.move(to: CGPoint(x: rect.minX, y: bottomY))
            path.addLine(to: CGPoint(x: midX, y: bottomY))
            path.addLine(to: CGPoint(x: midX, y: rect.midY))
        }
        return path
    }
}

