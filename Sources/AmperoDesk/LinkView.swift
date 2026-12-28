import SwiftUI
import CoreMIDI

/// "Link Pedals": one screen for both pedals. It shows the Ampero Control and
/// the Ampero II Stomp together, draws a line from each Control footswitch to
/// the Stomp function it sends, and runs a wizard:
///   1. What to set up (Stomp mode, Patch mode, Drum machine or Looper)
///   2. Footswitch 1...4 on the Control
///   3. The bank number and the bank name on the Control
struct LinkView: View {
    @EnvironmentObject var control: AmperoControlBLE
    @EnvironmentObject var midi: StompMIDI
    @EnvironmentObject var bridge: BLEMidiBridge

    /// Step 0 = what to set up, 1...4 = FS 1...4, 5 = bank and name.
    @State private var step = 0
    @State private var mode: WizardMode?
    /// The four switches the wizard builds. Nothing goes into a bank until
    /// the last step, so the bank number can still change.
    @State private var plan: [Choice] = [.none, .none, .none, .none]
    /// How each Control footswitch works: toggle, single, momentary, hold or a custom CC.
    @State private var kinds: [SwitchKind] = [.single, .single, .single, .single]
    /// The number and value each footswitch sends when it uses a custom CC.
    @State private var customCCs: [CustomCC] = [CustomCC(), CustomCC(), CustomCC(), CustomCC()]
    /// True while the FS step asks how the switch works (after the target is picked).
    @State private var pickingKind = false
    @State private var showAll = false
    @State private var rhythmChoice = 11
    @State private var bankNumber = 1
    @State private var bankName = ""
    @State private var bankTouched = false
    @State private var appliedBank: Int?
    /// The saved bank the "How the switches connect" map shows (0...99).
    /// -1 = follow the bank that is open on the Ampero Control page.
    @AppStorage("linkMapBank") private var mapBankRaw: Int = -1

    private static let totalSteps = 6

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    devicesCard
                    linkMapCard
                    wizardCard
                    Text("The Control sends each switch message from its MIDI OUT jack to the Stomp MIDI IN jack. Pushing the bank at the end of the wizard stores it on the Ampero Control.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .onChange(of: step) { newStep in
            pickingKind = false
            if newStep == 5 && !bankTouched {
                bankNumber = control.selectedBankIndex + 1
                bankName = control.bank.name == "New bank" ? "" : control.bank.name
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Link Pedals")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("The Ampero Control and the Ampero II Stomp on one screen. See what each Control switch does, and set all four with the wizard.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            HStack(spacing: 7) {
                StatusDot(color: bothReady ? Palette.green : Palette.muted.opacity(0.5))
                Text(bothReady ? "Both pedals ready" : (control.isConnected || midi.isOutputConnected ? "One pedal ready" : "No pedal connected"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(bothReady ? Palette.green : Palette.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 16)
    }

    private var bothReady: Bool { control.isConnected && midi.isOutputConnected }

    // MARK: - Both devices

    private var devicesCard: some View {
        HStack(alignment: .top, spacing: 14) {
            controlDeviceTile
            stompDeviceTile
        }
    }

    private var controlDeviceTile: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                    Text("Ampero Control")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Spacer(minLength: 8)
                    StatusDot(color: control.isConnected ? Palette.green : (control.isScanning ? Palette.accent : Palette.muted.opacity(0.5)))
                    Text(control.isConnected ? "Bluetooth connected" : (control.isScanning ? "Scanning…" : "Not connected"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(control.isConnected ? Palette.green : Palette.muted)
                }
                Text("Bank \(control.selectedBankIndex + 1) · \(control.bank.name.isEmpty ? "No name" : control.bank.name) · 4 footswitches (Ampero Control page).")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if control.isConnected {
                        Button {
                            control.disconnect()
                        } label: { Label("Disconnect", systemImage: "xmark.circle") }
                            .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                    } else {
                        Button {
                            control.scan()
                        } label: { Label(control.isScanning ? "Scanning…" : "Scan Bluetooth", systemImage: "magnifyingglass") }
                            .buttonStyle(PillButtonStyle(color: Palette.accent, compact: true))
                            .disabled(control.isScanning)
                    }
                    if control.isBusy { ProgressView().controlSize(.small) }
                    Spacer(minLength: 0)
                }
                if !control.isConnected && !control.devices.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(control.devices) { device in
                                Button {
                                    control.connect(device)
                                } label: {
                                    Label(device.name, systemImage: "bluetooth")
                                }
                                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                            }
                        }
                    }
                }
                if !control.isConnected {
                    Text("Hold FS 2 + 3 on the Control until the Bluetooth dot flashes, then scan.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var stompDeviceTile: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "guitars")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.teal)
                    Text("Ampero II Stomp")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Spacer(minLength: 8)
                    StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.5))
                    Text(midi.isOutputConnected ? "USB MIDI ready" : "Not connected")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(midi.isOutputConnected ? Palette.green : Palette.muted)
                }
                Text(stompPatchLine)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 8) {
                    Picker("MIDI output", selection: Binding<MIDIUniqueID?>(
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
                    .frame(maxWidth: 240)
                    .disabled(midi.destinations.isEmpty)
                    Button {
                        midi.refresh()
                    } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Spacer(minLength: 0)
                }
                if !midi.isOutputConnected {
                    Text(midi.destinations.isEmpty
                         ? "Connect the Stomp to this Mac with USB, then press Refresh."
                         : "Choose the Stomp MIDI output above.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var stompPatchLine: String {
        guard let number = midi.currentPresetNumber else {
            return midi.isOutputConnected ? "Waiting for the Stomp to send its patch." : "The current patch and its effects show here."
        }
        return "Patch \(patchLabel(number)) · \(midi.currentPresetName)"
    }

    // MARK: - What each Control switch sends

    private struct LinkInfo {
        let title: String
        let detail: String
        let cc: String
        let color: Color
        let icon: String
    }

    /// The saved bank the map shows, or nil when the map follows the open bank.
    private var mapBank: Int? {
        guard mapBankRaw >= 0, control.savedBank(mapBankRaw) != nil else { return nil }
        return mapBankRaw
    }

    /// The bank the map shows: the saved bank picked in the card, or the bank
    /// that is open on the Ampero Control page.
    private var shownBank: ControlBank {
        if let index = mapBank, let saved = control.savedBank(index) { return saved }
        return control.bank
    }

    /// True when the map shows the same bank that is open on the Control page.
    private var mapFollowsOpenBank: Bool {
        mapBank == nil || mapBank == control.selectedBankIndex
    }

    private var mapBankSelection: Binding<Int?> {
        Binding(get: { mapBank }, set: { mapBankRaw = $0 ?? -1 })
    }

    /// The switch type of footswitch `fs` in the shown bank: Single, Toggle, Momentary or Hold.
    private func modeName(_ fs: Int) -> String {
        let bank = shownBank
        guard bank.footswitches.indices.contains(fs) else { return "" }
        return bank.footswitches[fs].mode.rawValue
    }

    /// What footswitch `fs` (0...3) sends now, or nil when the switch is empty.
    private func linkInfo(_ fs: Int) -> LinkInfo? {
        let bank = shownBank
        let mode = modeName(fs)
        if let slot = control.slot(ofFootswitch: fs, in: bank) {
            let label = AmperoControlBLE.slotLabel(slot)
            let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
            let values = bank.footswitches[fs].mode == .momentary ? "127 press, 0 release" : "127 / 0"
            return LinkInfo(title: "\(label) · \(name.isEmpty ? "Effect" : name)",
                            detail: "Effect on / off",
                            cc: "CC \(StompCC.slotBase + slot) · \(values) · \(mode)",
                            color: Palette.accent, icon: "power")
        }
        if let key = control.looperKey(ofFootswitch: fs, in: bank) {
            return LinkInfo(title: key == .rec ? "Looper REC / DUB" : "Looper \(key.label)",
                            detail: "Looper key",
                            cc: "CC \(key.cc) = \(key.value) · \(mode)",
                            color: looperColor(key), icon: key.icon)
        }
        if let patch = control.patch(ofFootswitch: fs, in: bank) {
            return LinkInfo(title: "Patch \(patchLabel(patch))", detail: "Load this Stomp patch",
                            cc: "CC 0 = \(patch / 128) · PC \(patch % 128) · \(mode)",
                            color: Palette.teal, icon: "rectangle.stack")
        }
        if let sent = control.stompCC(ofFootswitch: fs, in: bank), sent.cc == StompCC.drumRhythm {
            return LinkInfo(title: "Drum rhythm \(StompDrumRhythm.label(sent.value))", detail: "Drum pattern",
                            cc: "CC 38 = \(sent.value) · \(mode)", color: Palette.accent, icon: "metronome")
        }
        guard let sent = control.stompCC(ofFootswitch: fs, in: bank) else { return nil }
        if sent.cc == 25, (2...3).contains(sent.value) {
            return LinkInfo(title: "Scene \(sent.value)", detail: "Scene of this patch",
                            cc: "CC 25 = \(sent.value) · \(mode)", color: Palette.teal, icon: "square.stack.3d.up")
        }
        if let f = Self.functions.first(where: { $0.cc == sent.cc }) {
            let values = f.toggle ? "CC \(f.cc) · \(bank.footswitches[fs].mode == .momentary ? "127 press, 0 release" : "127 / 0") · \(mode)" : "CC \(f.cc) = \(f.value) · \(mode)"
            return LinkInfo(title: f.name, detail: f.detail, cc: values, color: f.color, icon: f.icon)
        }
        return LinkInfo(title: "CC \(sent.cc) = \(sent.value)", detail: "Other message",
                        cc: "", color: Palette.muted, icon: "questionmark")
    }

    private func looperColor(_ key: StompLooperKey) -> Color {
        switch key {
        case .rec: return Palette.red
        case .play: return Palette.green
        case .dub: return Palette.violet
        case .stop: return Color(red: 0.80, green: 0.83, blue: 0.90)
        }
    }

    private func patchLabel(_ patch: Int) -> String {
        String(format: "P%02d-%d", patch / 3, patch % 3 + 1)
    }

    /// The last short message that came from the Control (Bluetooth, or in on
    /// the Stomp MIDI input when the Control is wired to the Stomp).
    private var lastSwitchMessage: [UInt8]? {
        if let bt = bridge.lastMessages.last(where: { $0.count >= 3 && $0[0] < 0xF0 }),
           bridge.lastMessageDate >= midi.lastInputDate {
            return bt
        }
        if !midi.lastInputMessage.isEmpty { return midi.lastInputMessage }
        if let bt = bridge.lastMessages.last(where: { $0.count >= 3 && $0[0] < 0xF0 }) { return bt }
        return nil
    }

    /// True when the last message came from this footswitch.
    private func isLive(_ fs: Int) -> Bool {
        let bank = shownBank
        guard let message = lastSwitchMessage, message.count >= 3, message[0] & 0xF0 == 0xB0,
              control.patch(ofFootswitch: fs, in: bank) == nil,
              let sent = control.stompCC(ofFootswitch: fs, in: bank) else { return false }
        let cc = Int(message[1]), value = Int(message[2])
        guard sent.cc == cc else { return false }
        if control.slot(ofFootswitch: fs, in: bank) != nil { return true }
        if sent.cc == StompCC.drumRhythm { return sent.value == value }
        return sent.value == value || sent.value == 0 || sent.value == 127
    }

    // MARK: - The map with lines

    /// The wizard step for `fs` that is not in a bank yet (a draft).
    private func draftInfo(_ fs: Int) -> LinkInfo? {
        // Drafts belong to the open bank, so they show only while the map follows it.
        guard mapFollowsOpenBank, linkInfo(fs) == nil else { return nil }
        return planInfo(plan[fs], fs: fs)
    }

    private var linkMapCard: some View {
        let unset = (0..<4).filter { linkInfo($0) == nil && draftInfo($0) == nil }.count
        let drafts = (0..<4).filter { draftInfo($0) != nil }.count
        let shown = shownBank
        let shownName = shown.name.isEmpty ? "No name" : shown.name
        return Panel(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    SectionTitle(title: "How the switches connect", subtitle: "Line from each Control footswitch to the Stomp", icon: "point.topleft.down.curvedto.point.bottomright.up")
                    Spacer(minLength: 0)
                    Text("MAP BANK")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(Palette.muted)
                    Picker("Map bank", selection: mapBankSelection) {
                        Text("Follow Control page · Bank \(control.selectedBankIndex + 1)").tag(Int?.none)
                        ForEach(control.savedBankIndices, id: \.self) { index in
                            let savedName = control.savedBank(index).map { $0.name } ?? ""
                            Text("Bank \(index + 1) · \(savedName.isEmpty ? "No name" : savedName)").tag(Int?.some(index))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 270)
                    .help("Pick the Control bank the map shows. Saved banks only. The bank on the Ampero Control page does not change.")
                    if !mapFollowsOpenBank {
                        Tag(text: "SAVED BANK · NOT THE OPEN ONE", color: Palette.teal)
                    }
                    if drafts > 0 {
                        Tag(text: "\(drafts) WIZARD DRAFT · NOT IN A BANK YET", color: Palette.accent)
                    }
                    if unset > 0 {
                        Tag(text: "\(unset) NOT SET", color: Palette.muted)
                    }
                    if unset == 0 && drafts == 0 {
                        Tag(text: "ALL 4 SET", color: Palette.green)
                    }
                }
                Text("Showing bank \(shown.index + 1) · \(shownName)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                HStack(spacing: 0) {
                    Text("AMPERO CONTROL")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(Palette.accent)
                        .frame(width: 118, alignment: .leading)
                    Spacer(minLength: 0)
                    Text("AMPERO II STOMP")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(Palette.teal)
                }
                VStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { fs in
                        linkRow(fs)
                    }
                }
                Text("Pick the bank to show in MAP BANK above: the open bank on the Ampero Control page, or any saved bank. This does not change the bank on the Control page. Right-click a row to pick a different message for that footswitch; the change goes into the bank the map shows. A switch the wizard picked shows as DRAFT (dotted line) until you press Put in bank. A switch and its line light up while its message comes in.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.9))
            }
        }
    }

    private func linkRow(_ fs: Int) -> some View {
        let draft = draftInfo(fs)
        let link = linkInfo(fs) ?? draft
        let live = isLive(fs)
        let lineColor = link == nil ? Palette.muted.opacity(0.35) : (live ? Palette.green : link!.color)
        return HStack(spacing: 0) {
            // The Control footswitch. Click it to step on it.
            Button {
                for message in control.tapMessages(fs, in: shownBank) {
                    _ = midi.forwardFromControl(message)
                }
            } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 5) {
                        ZStack {
                            Circle().fill(live ? Palette.green.opacity(0.35) : Color.white.opacity(0.07))
                            Circle().stroke(live ? Palette.green : Color.white.opacity(0.22), lineWidth: live ? 2 : 1)
                            Text("\(fs + 1)")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(live ? Color.black.opacity(0.85) : Palette.text)
                        }
                        .frame(width: 22, height: 22)
                        Text("FS \(fs + 1)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Palette.text)
                    }
                    Text(link?.title ?? "not set")
                        .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .foregroundStyle(link == nil ? Palette.muted.opacity(0.8) : Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(width: 118)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(live ? Palette.green.opacity(0.12) : Color.white.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(live ? Palette.green.opacity(0.7) : Palette.stroke, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // The line from the switch to the Stomp.
            ConnectorLine()
                .stroke(lineColor, style: StrokeStyle(lineWidth: live ? 2.6 : 1.8, lineCap: .round, lineJoin: .round, dash: link == nil ? [5, 5] : (draft != nil ? [4, 4] : [])))
                .frame(height: 16)
                .frame(maxWidth: .infinity)
                .shadow(color: lineColor.opacity(live ? 0.8 : 0), radius: 5)

            // The Stomp function.
            HStack(spacing: 8) {
                if let link {
                    Image(systemName: link.icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(link.color)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(link.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(draft == nil ? "\(link.detail) · \(link.cc)" : "Wizard draft · press Put in bank — \(link.cc)")
                            .font(.system(size: 9))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                    if draft != nil {
                        Tag(text: "DRAFT", color: Palette.accent)
                    }
                } else {
                    Image(systemName: "minus.circle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted.opacity(0.7))
                    Text("No message yet")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.8))
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(width: 300, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(link == nil ? Color.white.opacity(0.025) : link!.color.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(link == nil ? Palette.stroke : link!.color.opacity(live ? 0.8 : 0.35), lineWidth: 1))
        }
        .contentShape(Rectangle())
        .contextMenu { mapMenu(fs) }
        .help("Click the FS \(fs + 1) switch to step on it. Right-click the row to pick a different message for footswitch \(fs + 1).")
    }

    // MARK: - Right-click a row to change its message

    /// The footswitch setup for a switch type: switch mode plus its messages.
    /// nil when the choice has nothing to send.
    private func buildConfig(choice: Choice, kind: SwitchKind, custom: CustomCC) -> FootswitchConfig? {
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

    /// Write one footswitch of the bank the map shows (saved bank or open bank).
    private func setMapSwitch(_ fs: Int, choice: Choice, kind: SwitchKind, custom: CustomCC = CustomCC()) {
        guard let config = buildConfig(choice: choice, kind: kind, custom: custom) else { return }
        let index = shownBank.index
        control.updateBank(index) { bank in
            guard bank.footswitches.indices.contains(fs) else { return }
            bank.footswitches[fs] = config
        }
        appliedBank = nil
    }

    /// Write one free MIDI message (not a Stomp command) to footswitch `fs` of
    /// the bank the map shows: a Program Change or a Control Change on the MIDI jack.
    private func setFreeSwitch(_ fs: Int, type: MidiActionType, data1: Int, data2: Int = 0) {
        let index = shownBank.index
        let config = AmperoControlBLE.freeConfig(type: type, channel: 0, data1: data1, data2: data2, route: .midi)
        control.updateBank(index) { bank in
            guard bank.footswitches.indices.contains(fs) else { return }
            bank.footswitches[fs] = config
        }
        appliedBank = nil
    }

    /// Take footswitch `fs` off the bank the map shows and leave it empty.
    private func clearMapSwitch(_ fs: Int) {
        let index = shownBank.index
        control.updateBank(index) { bank in
            guard bank.footswitches.indices.contains(fs) else { return }
            bank.footswitches[fs] = FootswitchConfig()
        }
        appliedBank = nil
    }

    /// The wizard choice that matches the message footswitch `fs` sends now.
    private func currentChoice(_ fs: Int) -> Choice? {
        let bank = shownBank
        if let slot = control.slot(ofFootswitch: fs, in: bank) { return .slot(slot) }
        if let key = control.looperKey(ofFootswitch: fs, in: bank) { return .looper(key) }
        if let patch = control.patch(ofFootswitch: fs, in: bank) { return .patch(patch) }
        guard let sent = control.stompCC(ofFootswitch: fs, in: bank) else { return nil }
        if sent.cc == StompCC.drumRhythm { return .rhythm(sent.value) }
        if let f = Self.functions.first(where: { $0.cc == sent.cc }) { return .function(f.id) }
        return nil
    }

    private func slotTitle(_ slot: Int) -> String {
        let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
        return "\(AmperoControlBLE.slotLabel(slot)) · \(name.isEmpty ? "Effect" : name)"
    }

    private var patchChoices: [Int] {
        let bank = (midi.currentPresetNumber ?? 0) / 3
        return Array((bank * 3)..<(bank * 3 + 3))
    }

    /// The right-click menu of a map row: pick a different message for this footswitch.
    @ViewBuilder
    private func mapMenu(_ fs: Int) -> some View {
        let bank = shownBank
        let bankLabel = bank.name.isEmpty ? "No name" : bank.name
        Section("Footswitch \(fs + 1) · bank \(bank.index + 1) · \(bankLabel)") {
            Menu("Effect on the Stomp · on / off (Toggle)") {
                ForEach(0..<12, id: \.self) { slot in
                    Button(slotTitle(slot)) { setMapSwitch(fs, choice: .slot(slot), kind: .onOff) }
                }
            }
            Menu("Effect on the Stomp · hold to act (Momentary)") {
                ForEach(0..<12, id: \.self) { slot in
                    Button(slotTitle(slot)) { setMapSwitch(fs, choice: .slot(slot), kind: .momentary) }
                }
            }
            Menu("Effect on the Stomp · one message (Single)") {
                ForEach(0..<12, id: \.self) { slot in
                    Button(slotTitle(slot)) { setMapSwitch(fs, choice: .slot(slot), kind: .single) }
                }
            }
            Menu("Looper key") {
                Button("Looper REC / DUB · CC 63 = 127") { setMapSwitch(fs, choice: .looper(.rec), kind: .single) }
                Button("Looper PLAY · CC 64 = 127") { setMapSwitch(fs, choice: .looper(.play), kind: .single) }
                Button("Looper STOP · CC 64 = 0") { setMapSwitch(fs, choice: .looper(.stop), kind: .single) }
            }
            Menu("Drum machine") {
                Button("Drum play / stop (Toggle)") { setMapSwitch(fs, choice: .function("drumPlay"), kind: .onOff) }
                Button("Drum page (Toggle)") { setMapSwitch(fs, choice: .function("drumMenu"), kind: .onOff) }
                Menu("Drum rhythm · one rhythm") {
                    ForEach(StompDrumRhythm.genres, id: \.self) { genre in
                        Menu(genre) {
                            ForEach(StompDrumRhythm.rhythms(in: genre)) { rhythm in
                                Button(rhythm.menuTitle) { setMapSwitch(fs, choice: .rhythm(rhythm.id), kind: .single) }
                            }
                        }
                    }
                }
            }
            Menu("Patch of the Stomp bank") {
                ForEach(patchChoices, id: \.self) { patch in
                    Button("Patch \(patchLabel(patch)) · CC 0 = \(patch / 128) + PC \(patch % 128)") {
                        setMapSwitch(fs, choice: .patch(patch), kind: .single)
                    }
                }
            }
            Menu("Stomp function") {
                ForEach(Self.functions) { f in
                    Button("\(f.name) · \(f.detail)") {
                        setMapSwitch(fs, choice: .function(f.id), kind: f.toggle ? .onOff : .single)
                    }
                }
            }
            Menu("Step or repeat (Single / Hold)") {
                ForEach(Self.functions.filter { !$0.toggle }) { f in
                    Button("\(f.name) · one message (Single)") {
                        setMapSwitch(fs, choice: .function(f.id), kind: .single)
                    }
                    Button("\(f.name) · hold to repeat (Hold)") {
                        setMapSwitch(fs, choice: .function(f.id), kind: .hold)
                    }
                }
            }
            Menu("MIDI only · send to another device, not the Stomp") {
                ForEach([0, 1, 2], id: \.self) { program in
                    Button("Program Change \(program)\(program == 0 ? " (amp patch 00)" : "") · channel 1 · MIDI jack") {
                        setFreeSwitch(fs, type: .programChange, data1: program)
                    }
                }
                Menu("Other program (0–127)") {
                    ForEach(0..<128, id: \.self) { program in
                        Button("Program Change \(program)") {
                            setFreeSwitch(fs, type: .programChange, data1: program)
                        }
                    }
                }
                Divider()
                Button("Control Change 80 = 127 · channel 1 · MIDI jack") {
                    setFreeSwitch(fs, type: .controlChange, data1: 80, data2: 127)
                }
            }
            if let current = currentChoice(fs) {
                Menu("Switch type of this message") {
                    ForEach(availableKinds(current).filter { $0 != .cc }) { kind in
                        Button(kind.title) { setMapSwitch(fs, choice: current, kind: kind) }
                    }
                }
            }
            Divider()
            Button("Clear footswitch \(fs + 1) (leave empty)") { clearMapSwitch(fs) }
                .disabled(linkInfo(fs) == nil)
        }
    }

    // MARK: - Wizard model

    /// The four setups the wizard can build.
    private enum WizardMode: String, CaseIterable, Identifiable {
        case stomp, patch, drum, looper

        var id: String { rawValue }

        var title: String {
            switch self {
            case .stomp: return "Stomp mode"
            case .patch: return "Patch mode"
            case .drum: return "Drum machine"
            case .looper: return "Looper"
            }
        }

        var subtitle: String {
            switch self {
            case .stomp: return "Each switch turns one effect of the current Stomp patch on or off."
            case .patch: return "Each switch loads a Stomp patch, or steps patches and banks."
            case .drum: return "Start and stop the drums, open the drum page, or pick a drum rhythm."
            case .looper: return "Record, play, overdub, stop, undo, half speed and reverse."
            }
        }

        var icon: String {
            switch self {
            case .stomp: return "power"
            case .patch: return "rectangle.stack"
            case .drum: return "metronome"
            case .looper: return "repeat"
            }
        }

        var color: Color {
            switch self {
            case .stomp: return Palette.accent
            case .patch: return Palette.teal
            case .drum: return Palette.accent
            case .looper: return Palette.violet
            }
        }
    }

    /// One footswitch in the wizard plan, before it goes into a bank.
    private enum Choice: Equatable {
        case none
        case slot(Int)
        case looper(StompLooperKey)
        case function(String)
        case rhythm(Int)
        case patch(Int)
    }

    /// How the Control footswitch itself works. The names on the Ampero
    /// Control page are Toggle, Single, Momentary and Hold.
    private enum SwitchKind: String, CaseIterable, Identifiable {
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

    private struct CustomCC: Equatable {
        var number: Int = 48
        var value: Int = 127
    }

    private struct StompFunction: Identifiable {
        let id: String
        let name: String
        let detail: String
        let cc: Int
        let value: Int
        let toggle: Bool
        let icon: String
        let color: Color
    }

    private static let functions: [StompFunction] = [
        StompFunction(id: "tap", name: "Tap tempo", detail: "Tap the tempo", cc: StompCC.tapTempo, value: 127, toggle: false, icon: "hand.tap", color: Palette.accent),
        StompFunction(id: "tuner", name: "Tuner", detail: "Tuner on / off", cc: StompCC.tuner, value: 127, toggle: true, icon: "tuningfork", color: Palette.teal),
        StompFunction(id: "looperMenu", name: "Looper page", detail: "Open / close the looper", cc: StompCC.looperMenu, value: 127, toggle: true, icon: "repeat", color: Palette.muted),
        StompFunction(id: "undo", name: "Undo / Redo", detail: "Last overdub", cc: StompCC.looperUndo, value: 127, toggle: false, icon: "arrow.uturn.backward", color: Palette.violet),
        StompFunction(id: "halfSpeed", name: "Looper ½ Speed", detail: "Half speed on / off", cc: StompCC.looperSpeed, value: 127, toggle: true, icon: "speedometer", color: Palette.violet),
        StompFunction(id: "reverse", name: "Looper Reverse", detail: "Reverse on / off", cc: StompCC.looperReverse, value: 127, toggle: true, icon: "arrow.uturn.left", color: Palette.violet),
        StompFunction(id: "drumMenu", name: "Drum machine", detail: "Open / close the drum page", cc: StompCC.drumMenu, value: 127, toggle: true, icon: "metronome", color: Palette.accent),
        StompFunction(id: "drumPlay", name: "Drum play / stop", detail: "Start / stop the drums", cc: StompCC.drumPlay, value: 127, toggle: true, icon: "play.fill", color: Palette.green),
        StompFunction(id: "patchDown", name: "Patch −", detail: "Previous patch", cc: StompCC.patchDown, value: 127, toggle: false, icon: "chevron.left", color: Palette.text),
        StompFunction(id: "patchUp", name: "Patch +", detail: "Next patch", cc: StompCC.patchUp, value: 127, toggle: false, icon: "chevron.right", color: Palette.text),
        StompFunction(id: "bankDown", name: "Bank −", detail: "Previous Stomp bank", cc: StompCC.bankDown, value: 127, toggle: false, icon: "chevron.left.2", color: Palette.text),
        StompFunction(id: "bankUp", name: "Bank +", detail: "Next Stomp bank", cc: StompCC.bankUp, value: 127, toggle: false, icon: "chevron.right.2", color: Palette.text),
        StompFunction(id: "scene2", name: "Scene 2", detail: "Scene 2 of this patch", cc: 25, value: 2, toggle: false, icon: "square.stack.3d.up", color: Palette.teal),
        StompFunction(id: "scene3", name: "Scene 3", detail: "Scene 3 of this patch", cc: 25, value: 3, toggle: false, icon: "square.stack.3d.up", color: Palette.teal)
    ]

    private func function(_ id: String) -> StompFunction? {
        Self.functions.first { $0.id == id }
    }

    // MARK: - Wizard card

    private var wizardCard: some View {
        Panel(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    SectionTitle(title: "Footswitch wizard", subtitle: wizardSubtitle, icon: "wand.and.stars")
                    Spacer(minLength: 8)
                    HStack(spacing: 5) {
                        ForEach(0..<Self.totalSteps, id: \.self) { index in
                            Capsule()
                                .fill(index <= step ? Palette.accent : Color.white.opacity(0.14))
                                .frame(width: index == step ? 18 : 8, height: 8)
                        }
                    }
                }
                if step == 0 {
                    modeStep
                } else if step < 5 {
                    footswitchStep(step - 1, mode: mode ?? .stomp)
                } else {
                    bankStep
                }
            }
        }
    }

    private var wizardSubtitle: String {
        switch step {
        case 0: return "Step 1 of \(Self.totalSteps) · What do you want to set up?"
        case 1...4: return "Step \(step + 1) of \(Self.totalSteps) · FS \(step) · \(pickingKind ? "switch type" : (mode?.title ?? ""))"
        default: return "Step \(Self.totalSteps) of \(Self.totalSteps) · Bank and name"
        }
    }

    // Step 0: what do you want to set up?

    private var modeStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What do you want to set up on the Ampero Control?")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
                ForEach(WizardMode.allCases) { item in
                    modeTile(item)
                }
            }
            Text(planEmpty
                 ? "The wizard then asks for footswitch 1, 2, 3 and 4, one at a time. At the end you pick the bank number, give the bank a name, and push it to the Control."
                 : "You already built: \(planSummary). Pick a setup again to change it, or go on to the bank.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if !planEmpty {
                HStack {
                    Spacer()
                    Button {
                        if !bankTouched { bankNumber = control.selectedBankIndex + 1 }
                        step = 5
                    } label: { Label("Go to the bank step", systemImage: "chevron.right") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                }
            }
        }
    }

    private func modeTile(_ item: WizardMode) -> some View {
        Button {
            mode = item
            step = 1
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(item.color)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.text)
                    Text(item.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if mode == item && !planEmpty {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.green)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(mode == item ? item.color.opacity(0.14) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(mode == item ? item.color.opacity(0.7) : Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.subtitle)
    }

    // Steps 1...4: one footswitch

    private func footswitchStep(_ fs: Int, mode: WizardMode) -> some View {
        let current = planInfo(plan[fs], fs: fs)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Palette.accent.opacity(0.2))
                    Circle().stroke(Palette.accent, lineWidth: 2)
                    Text("\(fs + 1)")
                        .font(.system(size: 13, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Palette.accent)
                }
                .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Choose what footswitch \(fs + 1) on the Ampero Control does")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text(current.map { "This wizard: \($0.title) · \($0.cc)" } ?? "This wizard: not set yet")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 8)
                Button {
                    plan[fs] = .none
                    kinds[fs] = .single
                    pickingKind = false
                    appliedBank = nil
                } label: { Label("Leave empty", systemImage: "minus.circle") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    .disabled(plan[fs] == .none)
                    .help("This switch gets no message.")
            }
            if pickingKind && plan[fs] != .none {
                kindSection(fs)
            } else {
            if showAll {
                Text("ALL STOMP TARGETS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(Palette.accent)
                slotsSection(fs)
                looperSection(fs)
                functionsSection(fs, ids: Self.functions.map(\.id))
            } else {
                switch mode {
                case .stomp:
                    slotsSection(fs)
                case .patch:
                    patchSection(fs)
                case .drum:
                    drumSection(fs)
                case .looper:
                    looperSection(fs)
                    functionsSection(fs, ids: ["undo", "looperMenu", "halfSpeed", "reverse"])
                }
            }
            HStack(spacing: 8) {
                Button {
                    step = max(0, step - 1)
                } label: { Label("Back", systemImage: "chevron.left") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                Button {
                    showAll.toggle()
                } label: { Label(showAll ? "Only \(mode.title) targets" : "Show every Stomp target", systemImage: showAll ? "line.3.horizontal.decrease.circle" : "square.grid.2x2") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                Spacer(minLength: 8)
                Button {
                    advance(from: fs)
                } label: { Label(plan[fs] == .none ? "Leave empty and go on" : "Keep and go on", systemImage: "chevron.right") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
            }
            }
        }
    }

    // The switch type: how the Control footswitch itself works.

    /// Pick a target for `fs` and go on to the switch type.
    private func choose(_ fs: Int, _ choice: Choice) {
        plan[fs] = choice
        kinds[fs] = defaultKind(choice)
        appliedBank = nil
        pickingKind = true
    }

    /// The CC and its ON / OFF values when a target can send two values
    /// (an effect slot or a Stomp function that turns on and off), else nil.
    private func pairInfo(_ choice: Choice) -> (cc: Int, on: Int, off: Int)? {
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
    private func holdMessage(_ choice: Choice) -> (cc: Int, value: Int)? {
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
    private func availableKinds(_ choice: Choice) -> [SwitchKind] {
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

    private func defaultKind(_ choice: Choice) -> SwitchKind {
        availableKinds(choice).first ?? .single
    }

    private func kindSection(_ fs: Int) -> some View {
        let choice = plan[fs]
        let options = availableKinds(choice)
        let selected = kinds[fs]
        let usual = defaultKind(choice)
        return VStack(alignment: .leading, spacing: 10) {
            Text("How should footswitch \(fs + 1) work?")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text("Footswitch \(fs + 1) does: \(planInfo(choice, fs: fs)?.title ?? ""). Pick the switch type.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
                ForEach(options) { kind in
                    kindTile(kind, selected: selected == kind, usual: kind == usual, choice: choice) {
                        if kind == .cc {
                            kinds[fs] = .cc
                            appliedBank = nil
                        } else {
                            kinds[fs] = kind
                            pickingKind = false
                            advance(from: fs)
                        }
                    }
                }
            }
            if selected == .cc {
                customCCRow(fs)
            }
            Text("On the Ampero Control page the switch types have these names: On / off = Toggle, One message = Single, Hold to act = Momentary, Press once, hold to repeat = Hold. Custom CC is Single with your own CC number and value.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button {
                    pickingKind = false
                } label: { Label("Back to the targets", systemImage: "chevron.left") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                Spacer(minLength: 8)
                Button {
                    pickingKind = false
                    advance(from: fs)
                } label: { Label("Keep and go on", systemImage: "chevron.right") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
            }
        }
    }

    private func kindTile(_ kind: SwitchKind, selected: Bool, usual: Bool, choice: Choice, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: kind.icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(kind.color)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(kind.title)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.text)
                        if usual {
                            Tag(text: "USUAL", color: Palette.green)
                        }
                    }
                    Text(kind.explain)
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.green)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? kind.color.opacity(0.14) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(selected ? kind.color.opacity(0.7) : Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(kind.explain)
    }

    private func customCCRow(_ fs: Int) -> some View {
        let current = customCCs[fs]
        return HStack(spacing: 10) {
            Text("CC number")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
            TextField("48", value: Binding(
                get: { customCCs[fs].number },
                set: { customCCs[fs].number = min(max($0, 0), 127); appliedBank = nil }
            ), format: .number)
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .bold, design: .monospaced))
            .foregroundStyle(Palette.accent)
            .multilineTextAlignment(.center)
            .frame(width: 46)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
            Text("Value")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
            TextField("127", value: Binding(
                get: { customCCs[fs].value },
                set: { customCCs[fs].value = min(max($0, 0), 127); appliedBank = nil }
            ), format: .number)
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .bold, design: .monospaced))
            .foregroundStyle(Palette.accent)
            .multilineTextAlignment(.center)
            .frame(width: 46)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
            Text("Footswitch \(fs + 1) sends CC \(current.number) = \(current.value) on each press.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
            Spacer(minLength: 0)
        }
    }

    private func advance(from fs: Int) {
        step = fs < 3 ? fs + 2 : 5
    }

    private func categoryTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(Palette.muted)
    }

    private var tileColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)]
    }

    @ViewBuilder
    private func slotsSection(_ fs: Int) -> some View {
        let slots = (0..<12).filter { midi.slotCodes.indices.contains($0) && midi.slotCodes[$0] != nil }
        VStack(alignment: .leading, spacing: 7) {
            categoryTitle("EFFECT ON THE STOMP · TURN IT ON / OFF")
            if slots.isEmpty {
                Text(midi.isOutputConnected
                     ? "The Stomp has not sent the effects of this patch yet. Open the Ampero II Stomp page to load them, or press “Show every Stomp target” for Tap tempo, the tuner and more."
                     : "Connect the Stomp by USB to list the effects of the current patch. You can still press “Show every Stomp target” for Tap tempo, the tuner and more.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 8) {
                    ForEach(slots, id: \.self) { slot in
                        let label = AmperoControlBLE.slotLabel(slot)
                        let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
                        functionTile(icon: "power",
                                     title: "\(label) · \(name.isEmpty ? "Effect" : name)",
                                     detail: "Effect on / off · CC \(StompCC.slotBase + slot)",
                                     color: Palette.accent,
                                     selected: plan[fs] == .slot(slot) && kinds[fs] != .cc) {
                            choose(fs, .slot(slot))
                        }
                    }
                }
            }
        }
    }

    private func patchSection(_ fs: Int) -> some View {
        let bank = (midi.currentPresetNumber ?? 0) / 3
        let patches = Array((bank * 3)..<(bank * 3 + 3))
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 7) {
                categoryTitle("LOAD A PATCH · STOMP BANK \(String(format: "%02d", bank))")
                LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 8) {
                    ForEach(patches, id: \.self) { patch in
                        functionTile(icon: "rectangle.stack",
                                     title: "Patch \(patchLabel(patch))",
                                     detail: "Load this patch · CC 0 = \(patch / 128) + PC \(patch % 128)",
                                     color: Palette.teal,
                                     selected: plan[fs] == .patch(patch) && kinds[fs] != .cc) {
                            choose(fs, .patch(patch))
                        }
                    }
                }
                if midi.currentPresetNumber == nil {
                    Text("The Stomp has not told the app its current patch yet. Connect it by USB and open the Ampero II Stomp page to show the right three patches. Patch −, Patch +, Bank − and Bank + work without it.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            functionsSection(fs, ids: ["patchDown", "patchUp", "bankDown", "bankUp"])
        }
    }

    private func drumSection(_ fs: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            functionsSection(fs, ids: ["drumPlay", "drumMenu"])
            VStack(alignment: .leading, spacing: 7) {
                categoryTitle("DRUM RHYTHM · ONE RHYTHM FOR THIS SWITCH")
                HStack(spacing: 8) {
                    Picker("Drum rhythm", selection: $rhythmChoice) {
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
                    Button {
                        choose(fs, .rhythm(rhythmChoice))
                    } label: { Label("FS \(fs + 1) selects this rhythm", systemImage: "metronome") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                    Spacer(minLength: 0)
                }
                Text("The Stomp selects a rhythm by number (CC 38, 1–100). It has no CC for rhythm up or down, so a switch picks one rhythm.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func looperSection(_ fs: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            categoryTitle("LOOPER KEYS")
            LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 8) {
                ForEach([StompLooperKey.rec, .play, .stop]) { key in
                    functionTile(icon: key.icon,
                                 title: key == .rec ? "Looper REC / DUB" : "Looper \(key.label)",
                                 detail: "Looper · CC \(key.cc) = \(key.value)",
                                 color: looperColor(key),
                                 selected: plan[fs] == .looper(key) && kinds[fs] != .cc) {
                        choose(fs, .looper(key))
                    }
                }
            }
        }
    }

    private func functionsSection(_ fs: Int, ids: [String]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            categoryTitle("STOMP FUNCTIONS")
            LazyVGrid(columns: tileColumns, alignment: .leading, spacing: 8) {
                ForEach(ids.compactMap { function($0) }) { f in
                    functionTile(icon: f.icon,
                                 title: f.name,
                                 detail: f.detail,
                                 color: f.color,
                                 selected: plan[fs] == .function(f.id) && kinds[fs] != .cc) {
                        choose(fs, .function(f.id))
                    }
                }
            }
        }
    }

    private func functionTile(icon: String, title: String, detail: String, color: Color, selected: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(detail)
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.green)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? color.opacity(0.16) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(selected ? color.opacity(0.7) : Palette.stroke, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(title): \(detail)")
    }

    // MARK: - Plan: describe, apply, push

    /// What the wizard plans for footswitch `fs`: its target plus the switch type.
    private func planInfo(_ choice: Choice, fs: Int) -> LinkInfo? {
        let kind = kinds[fs]
        if kind == .cc {
            let c = customCCs[fs]
            return LinkInfo(title: "Custom CC \(c.number) = \(c.value)", detail: "Control Change you picked",
                            cc: "CC \(c.number) = \(c.value) · Single", color: Palette.accent, icon: "slider.horizontal.3")
        }
        guard let base = basePlanInfo(choice) else { return nil }
        switch kind {
        case .onOff:
            let text = pairInfo(choice).map { "CC \($0.cc) · 127 / 0 · Toggle" } ?? base.cc
            return LinkInfo(title: base.title, detail: base.detail, cc: text, color: base.color, icon: base.icon)
        case .single:
            return LinkInfo(title: base.title, detail: base.detail, cc: "\(base.cc) · Single", color: base.color, icon: base.icon)
        case .momentary:
            let text = pairInfo(choice).map { "CC \($0.cc) · \($0.on) press, \($0.off) release · Momentary" } ?? base.cc
            return LinkInfo(title: base.title, detail: base.detail, cc: text, color: base.color, icon: base.icon)
        case .hold:
            return LinkInfo(title: base.title, detail: base.detail, cc: "\(base.cc) · Hold repeats", color: base.color, icon: base.icon)
        case .cc:
            return base
        }
    }

    private func basePlanInfo(_ choice: Choice) -> LinkInfo? {
        switch choice {
        case .none:
            return nil
        case .slot(let slot):
            let label = AmperoControlBLE.slotLabel(slot)
            let name = midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : ""
            return LinkInfo(title: "\(label) · \(name.isEmpty ? "Effect" : name)", detail: "Effect on / off",
                            cc: "CC \(StompCC.slotBase + slot) · 127 / 0", color: Palette.accent, icon: "power")
        case .looper(let key):
            return LinkInfo(title: key == .rec ? "Looper REC / DUB" : "Looper \(key.label)", detail: "Looper key",
                            cc: "CC \(key.cc) = \(key.value)", color: looperColor(key), icon: key.icon)
        case .function(let id):
            guard let f = function(id) else { return nil }
            return LinkInfo(title: f.name, detail: f.detail,
                            cc: f.toggle ? "CC \(f.cc) · 127 / 0" : "CC \(f.cc) = \(f.value)",
                            color: f.color, icon: f.icon)
        case .rhythm(let number):
            return LinkInfo(title: "Drum rhythm \(StompDrumRhythm.label(number))", detail: "Drum pattern",
                            cc: "CC 38 = \(number)", color: Palette.accent, icon: "metronome")
        case .patch(let patch):
            return LinkInfo(title: "Patch \(patchLabel(patch))", detail: "Load this Stomp patch",
                            cc: "CC 0 = \(patch / 128) · PC \(patch % 128)",
                            color: Palette.teal, icon: "rectangle.stack")
        }
    }

    private var planEmpty: Bool {
        plan.allSatisfy { $0 == .none }
    }

    private var planSummary: String {
        (0..<4).map { fs in
            "FS \(fs + 1) → \(planInfo(plan[fs], fs: fs)?.title ?? "empty")"
        }.joined(separator: " · ")
    }

    // Step 5: the bank number, the bank name, and the push to the Control.

    private var bankStep: some View {
        let number = min(max(bankNumber, 1), 100)
        let name = bankName.trimmingCharacters(in: .whitespaces)
        let applied = appliedBank == number
        return VStack(alignment: .leading, spacing: 12) {
            Text("Which bank on the Ampero Control gets these four switches?")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
            HStack(alignment: .center, spacing: 16) {
                HStack(spacing: 8) {
                    Text("Bank")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Button { changeBank(-1) } label: { Image(systemName: "chevron.left").frame(width: 26, height: 26) }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(number <= 1)
                    TextField("", value: Binding(get: { number }, set: { bankNumber = min(max($0, 1), 100); appliedBank = nil }), format: .number)
                        .textFieldStyle(.plain)
                        .font(.system(size: 18, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Palette.accent)
                        .multilineTextAlignment(.center)
                        .frame(width: 46)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
                    Button { changeBank(1) } label: { Image(systemName: "chevron.right").frame(width: 26, height: 26) }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(number >= 100)
                    Text("of 100")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                }
                HStack(spacing: 8) {
                    Text("Name")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    TextField("EVH, Satch, Vai…", text: Binding(get: { bankName }, set: { bankName = String($0.prefix(16)); appliedBank = nil }))
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .frame(width: 230)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                    Text("\(16 - bankName.count) letters left")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.muted.opacity(0.8))
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Bank \(number) · \(name.isEmpty ? "No name" : name) gets:")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.text)
                ForEach(0..<4, id: \.self) { fs in
                    let info = planInfo(plan[fs], fs: fs)
                    HStack(spacing: 8) {
                        Text("FS \(fs + 1)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 34, alignment: .leading)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.muted)
                        Text(info == nil ? "empty — no message" : "\(info!.title) · \(info!.detail) · \(info!.cc)")
                            .font(.system(size: 10, weight: info == nil ? .regular : .semibold))
                            .foregroundStyle(info == nil ? Palette.muted : Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
            HStack(spacing: 8) {
                Button {
                    step = 4
                } label: { Label("Back to FS 4", systemImage: "chevron.left") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                Button {
                    step = 0
                } label: { Label("Start again", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                Spacer(minLength: 8)
                if control.isBusy { ProgressView().controlSize(.small) }
                Button {
                    applyPlan()
                } label: { Label(applied ? "Saved in bank \(number) ✓" : "Put in bank \(number)", systemImage: "square.and.arrow.down") }
                    .buttonStyle(PillButtonStyle(color: applied ? Palette.green : Palette.accent, filled: !applied, compact: true))
                    .help("Write these four switches and the name into bank \(number) in the app.")
                Button {
                    if !applied { applyPlan() }
                    control.confirmWriteSelectedBank()
                } label: { Label("Push to Ampero Control", systemImage: "arrow.up.circle.fill") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent))
                    .disabled(!control.isConnected || control.isBusy)
                    .help(control.isConnected
                          ? "Write bank \(number) to the Ampero Control over Bluetooth."
                          : "Connect to the Ampero Control above first (Scan Bluetooth).")
            }
            Text(bankHint(applied: applied, number: number))
                .font(.system(size: 10))
                .foregroundStyle(control.noticeIsError ? Palette.red : Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bankHint(applied: Bool, number: Int) -> String {
        if applied {
            return control.isConnected
                ? "Bank \(number) is ready in the app. Press Push to Ampero Control to store it on the pedal."
                : "Bank \(number) is saved in the app. Connect the Ampero Control above (Scan Bluetooth), then press Push to Ampero Control — or write it later from the Ampero Control page."
        }
        if let notice = control.notice {
            return notice
        }
        return "Put in bank \(number) writes the switches into bank \(number) in the app (bank that is open on the Ampero Control page). Push stores the whole bank on the Control over Bluetooth."
    }

    private func changeBank(_ delta: Int) {
        bankNumber = min(max(bankNumber + delta, 1), 100)
        appliedBank = nil
    }

    /// Write the plan into bank `bankNumber` and give the bank its name.
    private func applyPlan() {
        let number = min(max(bankNumber, 1), 100)
        let name = bankName.trimmingCharacters(in: .whitespaces)
        control.selectBank(number - 1)
        control.setBankName(name.isEmpty ? "Bank \(number)" : name)
        for (fs, choice) in plan.enumerated() {
            let kind = kinds[fs]
            if kind == .cc {
                let c = customCCs[fs]
                control.assignFootswitch(fs, cc: c.number, value: c.value, name: "custom CC \(c.number) = \(c.value)")
                continue
            }
            if choice == .none {
                control.clearFootswitch(fs)
                continue
            }
            switch kind {
            case .single:
                switch choice {
                case .slot(let slot):
                    control.assignFootswitch(fs, toSlot: slot)
                case .looper(let key):
                    control.assignFootswitch(fs, cc: key.cc, value: key.value, name: key.title)
                case .function(let id):
                    guard let f = function(id) else { continue }
                    control.assignFootswitch(fs, cc: f.cc, value: f.value, name: f.name)
                case .rhythm(let rhythm):
                    control.assignFootswitch(fs, cc: StompCC.drumRhythm, value: rhythm,
                                             name: "Drum rhythm \(StompDrumRhythm.label(rhythm))")
                case .patch(let patch):
                    control.assignFootswitchPatch(fs, patch: patch, name: "patch \(patchLabel(patch))")
                case .none:
                    control.clearFootswitch(fs)
                }
            case .onOff:
                switch choice {
                case .slot(let slot):
                    control.assignFootswitch(fs, toSlot: slot)
                case .function(let id):
                    guard let f = function(id) else { continue }
                    control.assignFootswitchToggle(fs, cc: f.cc, name: f.name)
                default:
                    break
                }
            case .momentary:
                guard let pair = pairInfo(choice) else { continue }
                control.assignFootswitchMomentary(fs, cc: pair.cc, on: pair.on, off: pair.off,
                                                  name: basePlanInfo(choice)?.title ?? "Momentary")
            case .hold:
                guard let message = holdMessage(choice) else { continue }
                control.assignFootswitchHold(fs, cc: message.cc, value: message.value,
                                             name: basePlanInfo(choice)?.title ?? "Hold")
            case .cc:
                break
            }
        }
        appliedBank = number
    }
}

/// A horizontal line with an arrow head, from a Control footswitch to the Stomp.
private struct ConnectorLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let y = rect.midY
        let start = CGPoint(x: rect.minX + 4, y: y)
        let end = CGPoint(x: rect.maxX - 12, y: y)
        path.move(to: start)
        path.addLine(to: end)
        path.move(to: CGPoint(x: end.x - 7, y: y - 5))
        path.addLine(to: end)
        path.addLine(to: CGPoint(x: end.x - 7, y: y + 5))
        return path
    }
}
