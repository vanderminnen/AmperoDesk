import SwiftUI

struct ControlView: View {
    @EnvironmentObject var control: AmperoControlBLE
    @EnvironmentObject var midi: StompMIDI
    @State private var selectedFS = 0
    @State private var templateRoute: OutputRoute = .midi
    @State private var showLog = false
    /// Switch choices the user made for the open Stomp patch.
    @State private var chosenIDs: [String] = []
    @State private var chosenPatchKey = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    connectionCard
                    suggestedSetupsCard
                    matchCard
                    bankBar
                    templateStrip
                    HStack(alignment: .top, spacing: 14) {
                        footswitchList
                        footswitchEditor
                    }
                    activityLog
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .onChange(of: patchKey) { _ in
            chosenIDs = []
            chosenPatchKey = ""
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ampero Control")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("Edit all four footswitches and write the bank to your pedal over Bluetooth.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            HStack(spacing: 7) {
                StatusDot(color: control.isConnected ? Palette.green : (control.isScanning ? Palette.accent : Palette.muted.opacity(0.5)))
                Text(control.isConnected ? "\(control.connectedName) connected" : (control.isScanning ? "Scanning…" : "Not connected"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(control.isConnected ? Palette.green : Palette.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 16)
    }

    // MARK: - Connection

    private var connectionCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(control.isConnected ? Palette.green.opacity(0.16) : Palette.accent.opacity(0.14))
                            .frame(width: 36, height: 36)
                        Image(systemName: control.isConnected ? "checkmark.circle.fill" : "dot.radiowaves.left.and.right")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(control.isConnected ? Palette.green : Palette.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(control.isConnected ? control.connectedName : "Pair with your Ampero Control")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text(connectionSubtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 10)
                    if control.isConnected {
                        Button {
                            control.disconnect()
                        } label: { Label("Disconnect", systemImage: "xmark.circle") }
                            .buttonStyle(PillButtonStyle(color: Palette.red, filled: false))
                    } else {
                        Button {
                            control.scan()
                        } label: {
                            Label(control.isScanning ? "Scanning…" : "Scan Bluetooth", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(PillButtonStyle(color: Palette.accent))
                        .disabled(control.isScanning)
                    }
                }
                if !control.isConnected && !control.devices.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(control.devices) { device in
                                Button {
                                    control.connect(device)
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: "bluetooth")
                                            .font(.system(size: 10, weight: .bold))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(device.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .lineLimit(1)
                                            Text("\(device.rssi) dBm · tap to connect")
                                                .font(.system(size: 9))
                                                .opacity(0.7)
                                        }
                                    }
                                }
                                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false))
                            }
                        }
                    }
                }
                if !control.isConnected && control.devices.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                        Text("Power the pedal, hold footswitches 2 + 3 until the Bluetooth dot flashes, then press Scan Bluetooth. You can edit offline now and write the bank after you connect.")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var connectionSubtitle: String {
        if control.isConnected {
            return control.state
        }
        if control.isBusy {
            return control.state
        }
        return "Hold FS 2 + 3 for Pair Mode, then scan. Only one app can be connected at a time."
    }

    // MARK: - Suggested setups

    private var suggestedSetupsCard: some View {
        Panel(padding: 16) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 10) {
                    SectionTitle(title: "Suggested setups for your Stomp", subtitle: "Pick one. Ampero Desk fills all 4 footswitches.", icon: "sparkles")
                    Spacer()
                    HStack(spacing: 7) {
                        StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.5))
                        Text(midi.isOutputConnected ? "Stomp found" : "Stomp not found on USB")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(midi.isOutputConnected ? Palette.green : Palette.muted)
                    }
                }
                Text(midi.isOutputConnected
                     ? "I can see your Stomp on USB: \(midi.selectedDestinationName). Choose what you want the Control to do."
                     : "Connect the Stomp to this Mac with USB, then press Refresh on the Ampero II Stomp page. You can still pick a setup now.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(StompGoal.all) { goal in
                            goalCard(goal)
                        }
                    }
                    .padding(.vertical, 2)
                }
                HStack(spacing: 9) {
                    Text("Send via")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Picker("", selection: $templateRoute) {
                        ForEach(OutputRoute.allCases) { route in
                            Text(route.rawValue).tag(route)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 250)
                    Text(templateRoute == .midi
                         ? "Use a MIDI cable from the Control to the Stomp."
                         : (templateRoute == .bluetooth
                            ? "Use the Control wirelessly through this Mac's MIDI Bridge. Open MIDI Bridge and connect the Control there."
                            : "Use a USB cable between the Control and the Stomp (the Control is not a USB host)."))
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func goalCard(_ goal: StompGoal) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: goal.icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(goal.isRecommended ? Palette.accent : Palette.teal)
                Text(goal.title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                if goal.isRecommended {
                    Tag(text: "START HERE", color: Palette.accent)
                }
            }
            Text(goal.subtitle)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.82))
                .lineLimit(2)
                .frame(height: 26, alignment: .topLeading)
            Text(goal.why)
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .lineLimit(3)
                .frame(height: 40, alignment: .topLeading)
            Button {
                applyGoal(goal)
            } label: {
                Label("Build this bank", systemImage: "wand.and.stars")
            }
            .buttonStyle(PillButtonStyle(color: goal.isRecommended ? Palette.accent : Palette.teal, filled: goal.isRecommended, compact: true))
        }
        .padding(11)
        .frame(width: 226, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.panelRaised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(goal.isRecommended ? Palette.accent.opacity(0.45) : Palette.stroke, lineWidth: 1))
    }

    private func applyGoal(_ goal: StompGoal) {
        guard let template = StompGoal.template(for: goal) else { return }
        control.applyTemplate(template, route: templateRoute)
        selectedFS = 0
    }

    // MARK: - Match the open Stomp patch

    /// Changes when the Stomp switches patch or scene; the chosen switches
    /// then go back to the app's own choice.
    private var patchKey: String {
        "\(midi.currentPresetNumber ?? -1)|\(midi.currentPresetName)|\(midi.currentScene)"
    }

    private var matchCard: some View {
        let custom = chosenPatchKey == patchKey ? chosenIDs : nil
        let match = StompPatchMatch.current(from: midi, selection: custom)
        return Panel(padding: 16) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 10) {
                    SectionTitle(title: "Match the patch on the Stomp",
                                 subtitle: "Copy the open patch onto the Control's 4 switches",
                                 icon: "wand.and.stars")
                    Spacer()
                    HStack(spacing: 7) {
                        StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.5))
                        Text(midi.isOutputConnected ? "Stomp on USB" : "Stomp not connected")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(midi.isOutputConnected ? Palette.green : Palette.muted)
                    }
                }
                if let match {
                    HStack(spacing: 10) {
                        Text(match.patchLabel)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Palette.accent)
                        Text(match.patchName.isEmpty ? "Unnamed patch" : match.patchName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                        Text("Scene \(match.scene + 1)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.violet)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Palette.violet.opacity(0.18)))
                        Spacer()
                    }
                    Text("The Stomp has 3 footswitches and the Control has 4: 7 switches in all. What the Stomp's own footswitches already do in this patch is not offered again here, so no two switches do the same. Pick from the rest: picked things fill Control FS 1, FS 2, FS 3 and FS 4 in the order you tap them. Tap a picked chip to take it out. Right-click a chip to move it to another switch, or right-click an FS card to pick what that switch does. A switch you leave out keeps what the bank had.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text("Stomp FS 1–3")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Palette.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Palette.accent.opacity(0.16)))
                        Text(StompPatchMatch.stompSwitches(from: midi)
                            .map { "FS \($0.id + 1) · \($0.title)" }
                            .joined(separator: "   ·   "))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.text.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(match.options) { option in
                            optionChip(option, order: match.selectedIDs.firstIndex(of: option.id), pickedCount: match.selectedIDs.count)
                        }
                    }
                    HStack(spacing: 9) {
                        ForEach(match.switches) { sw in
                            matchedSwitchCard(sw, liveOn: sw.slot.map { midi.slotStates.indices.contains($0) ? midi.slotStates[$0] : false }, options: match.options, picked: match.selectedIDs)
                        }
                    }
                    HStack(spacing: 9) {
                        Text("Send via")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                        Picker("", selection: $templateRoute) {
                            ForEach(OutputRoute.allCases) { route in
                                Text(route.rawValue).tag(route)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 250)
                        Text(templateRoute == .midi
                             ? "MIDI cable from the Control to the Stomp."
                             : (templateRoute == .bluetooth
                                ? "Wireless through this Mac's MIDI Bridge."
                                : "USB cable from the Control to the Stomp."))
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                        Spacer(minLength: 8)
                        if custom != nil {
                            Button {
                                chosenIDs = []
                                chosenPatchKey = ""
                            } label: { Label("Auto pick", systemImage: "arrow.counterclockwise") }
                                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                                .help("Use the app's own choice again: the slots that are ON first, then Tap tempo and Tuner")
                        }
                        Button {
                            control.applyPatchMatch(match, route: templateRoute)
                            selectedFS = 0
                        } label: { Label("Match the \(match.switches.count) switch\(match.switches.count == 1 ? "" : "es") to this patch", systemImage: "wand.and.stars") }
                            .buttonStyle(PillButtonStyle(color: Palette.accent))
                            .disabled(match.switches.isEmpty)
                    }
                    Text("An effect switch turns its slot on and off on the Stomp (CC 48–59). A scene switch sends CC 25 with the scene number. Tap tempo is CC 76, the Tuner CC 60, Patch −/+ CC 26/27, the Looper CC 62. The bank name and note follow the patch. Write the bank to save it on the Control.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(midi.isOutputConnected
                         ? "Pick a patch, or press Read name on the Ampero II Stomp page. Ampero Desk then reads its effect slots and shows the four switches for it here."
                         : "Connect the Ampero II Stomp by USB, open the Ampero II Stomp page and press Read name. Ampero Desk then reads the patch on the Stomp and fills the four switches here.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Give footswitch `fs` one free MIDI message for another device and show
    /// it in the footswitch editor below, so the message can be changed there.
    private func assignFree(_ fs: Int, type: MidiActionType, data1: Int, data2: Int = 0) {
        control.assignFootswitchFree(fs, type: type, channel: 0, data1: data1, data2: data2, route: .midi)
        selectedFS = fs
    }

    private func toggleChoice(_ id: String) {
        guard let match = StompPatchMatch.current(from: midi, selection: chosenPatchKey == patchKey ? chosenIDs : nil),
              match.options.contains(where: { $0.id == id && $0.stompFS == nil }) else { return }
        if chosenPatchKey != patchKey {
            chosenPatchKey = patchKey
            chosenIDs = match.selectedIDs
        }
        if let index = chosenIDs.firstIndex(of: id) {
            chosenIDs.remove(at: index)
        } else if chosenIDs.count < 4 {
            // A new chip goes to the next free switch (FS 1 first).
            chosenIDs.append(id)
        }
        // With 4 switches in use a new chip is not added here: take a switch
        // out first, or right-click the chip to give it to a chosen switch.
    }

    /// Put `id` on footswitch `fs` (0...3) in the user's own pick. Other picked
    /// things move down; the 4th is dropped when 5 would be in use.
    private func placeChoice(_ id: String, at fs: Int) {
        guard let match = StompPatchMatch.current(from: midi, selection: chosenPatchKey == patchKey ? chosenIDs : nil),
              match.options.contains(where: { $0.id == id && $0.stompFS == nil }) else { return }
        if chosenPatchKey != patchKey {
            chosenPatchKey = patchKey
            chosenIDs = match.selectedIDs
        }
        var ids = chosenIDs
        ids.removeAll { $0 == id }
        let at = min(max(fs, 0), ids.count)
        ids.insert(id, at: at)
        if ids.count > 4 { ids = Array(ids.prefix(4)) }
        chosenIDs = ids
    }

    private func optionChip(_ option: MatchOption, order: Int?, pickedCount: Int) -> some View {
        let chosen = order != nil
        let takenBy = option.stompFS
        let badge: String? = {
            guard let liveOn = option.liveOn else { return nil }
            if option.isEffect { return liveOn ? "ON" : "OFF" }
            if option.kind == .scene { return liveOn ? "NOW" : nil }
            return liveOn ? "ON" : nil
        }()
        return Button {
            toggleChoice(option.id)
        } label: {
            HStack(spacing: 7) {
                PedalTypeIcon(kind: option.kind, color: option.color, size: 26, off: option.liveOn == false || takenBy != nil)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(option.label)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(option.color)
                        if let badge, takenBy == nil {
                            Text(badge)
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundStyle(badge == "OFF" ? Palette.muted : Palette.green)
                        }
                    }
                    Text(option.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(takenBy == nil ? Palette.text : Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                if let takenBy {
                    Text("STOMP FS \(takenBy + 1)")
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .fixedSize()
                } else if let order {
                    Text("\(order + 1)")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Palette.background)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Palette.accent))
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 20, height: 20)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(chosen ? Palette.accent.opacity(0.14) : Palette.panelRaised))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(chosen ? Palette.accent.opacity(0.75) : Palette.stroke, lineWidth: chosen ? 1.5 : 1))
            .opacity(takenBy == nil ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(takenBy != nil)
        .help(takenBy.map { "Stomp footswitch \($0 + 1) already does this in this patch. It is not given to a second switch." }
              ?? (chosen
                  ? "Control switch \((order ?? 0) + 1): \(option.name). Click to take it out. Right-click to move it to another switch."
                  : (pickedCount >= 4
                     ? "\(option.kind.title): \(option.name) · CC \(option.cc). All 4 switches are in use: right-click to give it to a switch, or take a switch out first."
                     : "\(option.kind.title): \(option.name) · CC \(option.cc). Click to give it to Control switch \(pickedCount + 1).")))
        .contextMenu {
            if takenBy != nil {
                Text("Stomp FS \(takenBy! + 1) already does \(option.label) · \(option.name)")
            }
            Text("\(option.label) · \(option.name)")
            Divider()
            let targets = order == nil ? min(4, pickedCount + 1) : min(4, pickedCount)
            if takenBy == nil {
                ForEach(0..<targets, id: \.self) { fs in
                    Button(order == fs ? "FS \(fs + 1) ✓" : "Assign to FS \(fs + 1)") {
                        placeChoice(option.id, at: fs)
                    }
                }
            }
            if let order {
                Divider()
                Button("Take out of FS \(order + 1)") { toggleChoice(option.id) }
            }
        }
    }

    private func matchedSwitchCard(_ sw: MatchedFootswitch, liveOn: Bool?, options: [MatchOption], picked: [String]) -> some View {
        let currentID = picked.indices.contains(sw.id) ? picked[sw.id] : nil
        return HStack(spacing: 8) {
            PedalTypeIcon(kind: sw.kind, color: sw.color, size: 30)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(sw.color.opacity(0.16)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(sw.color.opacity(0.4), lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("FS \(sw.id + 1)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                    Text(sw.label)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(sw.color)
                    if let liveOn {
                        Text(liveOn ? "ON" : "OFF")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(liveOn ? Palette.green : Palette.muted)
                    }
                }
                Text(sw.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("\(sw.kind.title) · CC \(sw.cc)\(sw.sendsToggle ? " · toggle" : (sw.cc == StompCC.scene ? " = \(sw.value)" : ""))")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.panelRaised))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(sw.color.opacity(0.3), lineWidth: 1))
        .contentShape(Rectangle())
        .contextMenu {
            Text("What footswitch \(sw.id + 1) does")
            Divider()
            ForEach(options.filter { $0.stompFS == nil }) { option in
                Button {
                    placeChoice(option.id, at: sw.id)
                } label: {
                    Text(option.id == currentID
                         ? "\(option.label) · \(option.name) ✓"
                         : "\(option.label) · \(option.name) · CC \(option.cc)")
                }
            }
            Divider()
            Menu("MIDI only · send to another device, not the Stomp") {
                ForEach([0, 1, 2], id: \.self) { program in
                    Button("Program Change \(program)\(program == 0 ? " (amp patch 00)" : "") · channel 1 · MIDI jack") {
                        assignFree(sw.id, type: .programChange, data1: program)
                    }
                }
                Menu("Other program (0–127)") {
                    ForEach(0..<128, id: \.self) { program in
                        Button("Program Change \(program)") {
                            assignFree(sw.id, type: .programChange, data1: program)
                        }
                    }
                }
                Divider()
                Button("Control Change 80 = 127 · channel 1 · MIDI jack") {
                    assignFree(sw.id, type: .controlChange, data1: 80, data2: 127)
                }
            }
        }
        .help("Right-click to pick what footswitch \(sw.id + 1) does. To pick it, click its chip above.")
    }

    // MARK: - Bank bar

    private var bankBar: some View {
        Panel(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    SectionTitle(title: "Bank", subtitle: "100 banks · each bank has 4 footswitches", icon: "square.stack.3d.up")
                    Spacer()
                    if control.isBusy {
                        ProgressView().controlSize(.small)
                    }
                    if let notice = control.notice {
                        Text(notice)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(control.noticeIsError ? Palette.red : Palette.teal)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                    }
                    Button {
                        control.readSelectedBank()
                    } label: { Label("Read from pedal", systemImage: "arrow.down.circle") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
                        .disabled(!control.isConnected || control.isBusy)
                    Button {
                        control.confirmWriteSelectedBank()
                    } label: { Label("Write to pedal", systemImage: "arrow.up.circle.fill") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, compact: true))
                        .disabled(!control.isConnected || control.isBusy)
                    Button {
                        control.revertSelectedBank()
                    } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .help("Undo changes to this bank")
                        .disabled(!control.isDirty)
                }
                HStack(spacing: 10) {
                    HStack(spacing: 2) {
                        Button { control.selectBank(control.selectedBankIndex - 1) } label: {
                            Image(systemName: "chevron.left").frame(width: 28, height: 30)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(control.selectedBankIndex > 0 ? Palette.text : Palette.muted.opacity(0.35))
                        .disabled(control.selectedBankIndex == 0)

                        TextField("", value: Binding(
                            get: { control.selectedBankIndex + 1 },
                            set: { control.selectBank($0 - 1) }
                        ), format: .number)
                        .textFieldStyle(.plain)
                        .font(.system(size: 22, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Palette.accent)
                        .multilineTextAlignment(.center)
                        .frame(width: 54)

                        Button { control.selectBank(control.selectedBankIndex + 1) } label: {
                            Image(systemName: "chevron.right").frame(width: 28, height: 30)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(control.selectedBankIndex < 99 ? Palette.text : Palette.muted.opacity(0.35))
                        .disabled(control.selectedBankIndex == 99)
                    }
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.panelRaised))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.stroke, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("BANK NAME")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(Palette.muted)
                        TextField("Bank name", text: $control.bank.name)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .onChange(of: control.bank.name) { newValue in
                                if newValue.count > 16 { control.bank.name = String(newValue.prefix(16)) }
                                control.markDirty()
                            }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.panelRaised))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.stroke, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("NOTE")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(Palette.muted)
                        TextField("Optional note", text: $control.bank.note)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .onChange(of: control.bank.note) { _ in control.markDirty() }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.panelRaised))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Templates

    private var templateStrip: some View {
        Panel(padding: 16) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 10) {
                    SectionTitle(title: "Ampero II Stomp templates", subtitle: "Fill all 4 footswitches, then write the bank", icon: "wand.and.stars")
                    Spacer()
                    Text("Send via")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Picker("", selection: $templateRoute) {
                        ForEach(OutputRoute.allCases) { route in
                            Text(route.rawValue).tag(route)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 250)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(ControlTemplate.all) { template in
                            Button {
                                control.applyTemplate(template, route: templateRoute)
                                selectedFS = 0
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 7) {
                                        Image(systemName: template.icon)
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(Palette.accent)
                                        Text(template.title)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(Palette.text)
                                            .lineLimit(1)
                                    }
                                    Text(template.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Palette.muted)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(2)
                                        .frame(height: 26, alignment: .topLeading)
                                    Text("Use template")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(Palette.accent)
                                }
                                .padding(11)
                                .frame(width: 190, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.panelRaised))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Text("MIDI jack = cable from the Control to the Stomp. Bluetooth = through this Mac's MIDI Bridge. A template replaces the current bank contents, so write it only when you are happy with it.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Footswitch list

    private var footswitchList: some View {
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("FOOTSWITCH")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                ForEach(0..<4, id: \.self) { index in
                    let fs = control.bank.footswitches[index]
                    Button {
                        selectedFS = index
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(selectedFS == index ? Palette.accent : Color.white.opacity(0.06))
                                    .frame(width: 36, height: 36)
                                Text("\(index + 1)")
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                    .foregroundStyle(selectedFS == index ? Color.black.opacity(0.85) : Palette.text)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Footswitch \(index + 1)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.text)
                                HStack(spacing: 5) {
                                    Tag(text: fs.mode.rawValue, color: selectedFS == index ? Palette.accent : Palette.muted)
                                    Text("\(fs.groupA.count + (fs.usesGroupB ? fs.groupB.count : 0)) msg")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Palette.muted)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(selectedFS == index ? Palette.accent : Palette.muted.opacity(0.4))
                        }
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selectedFS == index ? Palette.accentSoft : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(selectedFS == index ? Palette.accent.opacity(0.35) : Color.clear, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Divider().overlay(Palette.stroke).padding(.vertical, 2)
                HStack(spacing: 7) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                    Text("Up to 16 messages per group. Each message has its own output route.")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 2)
            }
        }
        .frame(width: 206)
    }

    // MARK: - Footswitch editor

    private var footswitchEditor: some View {
        Panel(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                let fs = control.bank.footswitches[selectedFS]
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Footswitch \(selectedFS + 1)")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                        Text(fs.mode.explanation)
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Picker("Mode", selection: modeBinding) {
                        ForEach(FootswitchMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 330)
                }

                if fs.mode == .hold {
                    HStack(spacing: 8) {
                        Image(systemName: "timer")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.accent)
                        Text("Hold mode sends group A once when you release a short press. Group B repeats while you hold the footswitch. Set the repeat interval on each message in group B.")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.accentSoft))
                }

                groupEditor(label: fs.groupALabel, group: $control.bank.footswitches[selectedFS].groupA, showInterval: false)
                if fs.usesGroupB {
                    groupEditor(label: fs.groupBLabel, group: $control.bank.footswitches[selectedFS].groupB, showInterval: fs.mode == .hold)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var modeBinding: Binding<FootswitchMode> {
        Binding(
            get: { control.bank.footswitches[selectedFS].mode },
            set: { newMode in
                control.bank.footswitches[selectedFS].mode = newMode
                control.markDirty()
            }
        )
    }

    private func groupEditor(label: String, group: Binding<[MidiAction]>, showInterval: Bool) -> some View {
        let count = group.wrappedValue.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Palette.text.opacity(0.86))
                Text("\(count)/16")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(count >= 16 ? Palette.accent : Palette.muted)
                Spacer()
                Button {
                    guard group.wrappedValue.count < 16 else { return }
                    group.wrappedValue.append(MidiAction(toBluetooth: templateRoute == .bluetooth,
                                                         toUSB: templateRoute == .usb,
                                                         toMIDI: templateRoute == .midi))
                    control.markDirty()
                } label: { Label("Add message", systemImage: "plus") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: false, compact: true))
                    .disabled(count >= 16)
            }
            if count == 0 {
                Text("No messages yet. Add one above, or choose a Stomp template to fill this bank.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.025)))
            } else {
                VStack(spacing: 7) {
                    ForEach(Array(group.wrappedValue.enumerated()), id: \.element.id) { index, _ in
                        if index < group.wrappedValue.count {
                            MidiActionRow(
                                action: group[index],
                                number: index + 1,
                                showInterval: showInterval,
                                onChange: { control.markDirty() },
                                onDelete: {
                                    guard index < group.wrappedValue.count else { return }
                                    group.wrappedValue.remove(at: index)
                                    control.markDirty()
                                }
                            )
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.028)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    // MARK: - Activity log

    private var activityLog: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { showLog.toggle() }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: showLog ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                            Text("BLUETOOTH ACTIVITY")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1.1)
                        }
                        .foregroundStyle(Palette.muted)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if showLog && !control.log.isEmpty {
                        Button("Clear") { control.log.removeAll() }
                            .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    }
                    Text("\(control.log.count) events")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.muted.opacity(0.7))
                }
                if showLog {
                    if control.log.isEmpty {
                        Text("Connection and protocol messages will appear here.")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.muted)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 4) {
                                ForEach(control.log) { entry in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(entry.direction)
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundStyle(entry.direction == "RX" ? Palette.teal : (entry.direction == "TX" ? Palette.accent : Palette.muted))
                                            .frame(width: 26, alignment: .leading)
                                        Text(entry.text)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(Palette.text.opacity(0.88))
                                            .textSelection(.enabled)
                                        Spacer(minLength: 0)
                                        Text(entry.time, style: .time)
                                            .font(.system(size: 9, design: .monospaced))
                                            .foregroundStyle(Palette.muted.opacity(0.6))
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 150)
                    }
                }
            }
        }
        .onChange(of: control.log.count) { newCount in
            if newCount > 0 && control.noticeIsError && !showLog {
                withAnimation(.easeInOut(duration: 0.16)) { showLog = true }
            }
        }
    }
}

// MARK: - One MIDI message row

struct MidiActionRow: View {
    @Binding var action: MidiAction
    let number: Int
    let showInterval: Bool
    let onChange: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Text(String(format: "%02d", number))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 22, alignment: .leading)

                Picker("", selection: $action.type) {
                    ForEach(MidiActionType.allCases) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .labelsHidden()
                .frame(width: 94)

                Text("Ch")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Picker("", selection: $action.channel) {
                    ForEach(0..<16, id: \.self) { channel in
                        Text("\(channel + 1)").tag(channel)
                    }
                    Text("Omni").tag(16)
                }
                .labelsHidden()
                .frame(width: 66)

                Text(action.type == .programChange ? "Program" : (action.type == .controlChange ? "CC#" : "Note"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.muted)
                NumberField(value: $action.data1, range: 0...127, width: 44)

                if action.type != .programChange {
                    Text(action.type.secondByteLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    NumberField(value: $action.data2, range: 0...127, width: 44)
                }

                Spacer(minLength: 4)
                Button {
                    onDelete()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.red.opacity(0.9))
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Palette.red.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .help("Remove this message")
            }
            HStack(spacing: 7) {
                Text("Send to")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.muted)
                routeChip("Bluetooth", isOn: $action.toBluetooth, color: Palette.violet)
                routeChip("USB", isOn: $action.toUSB, color: Palette.teal)
                routeChip("MIDI", isOn: $action.toMIDI, color: Palette.accent)
                if showInterval {
                    Spacer(minLength: 4)
                    Image(systemName: "timer")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.muted)
                    Text("Repeat every")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    NumberField(value: $action.interval, range: 1...5000, width: 52)
                    Text("ms")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.muted)
                } else {
                    Spacer(minLength: 0)
                }
                Text(action.summary)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.muted.opacity(0.75))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.panelRaised.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
        .onChange(of: action) { _ in onChange() }
    }

    private func routeChip(_ title: String, isOn: Binding<Bool>, color: Color) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 9, weight: .bold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(isOn.wrappedValue ? color : Palette.muted.opacity(0.7))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isOn.wrappedValue ? color.opacity(0.13) : Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(isOn.wrappedValue ? color.opacity(0.35) : Palette.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct NumberField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let width: CGFloat

    var body: some View {
        TextField("", value: Binding(
            get: { value },
            set: { value = min(max($0, range.lowerBound), range.upperBound) }
        ), format: .number)
        .textFieldStyle(.plain)
        .font(.system(size: 11, weight: .semibold, design: .monospaced))
        .foregroundStyle(Palette.text)
        .multilineTextAlignment(.center)
        .frame(width: width)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.25)))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }
}
