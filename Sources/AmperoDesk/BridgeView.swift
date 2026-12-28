import SwiftUI
import CoreMIDI

struct BridgeView: View {
    @EnvironmentObject var bridge: BLEMidiBridge
    @EnvironmentObject var midi: StompMIDI

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    flowCard
                    HStack(alignment: .top, spacing: 14) {
                        sourceCard
                        targetCard
                    }
                    bridgeLog
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            bridge.onMidiMessage = { [weak midi] message in
                _ = midi?.forwardFromControl(message)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("MIDI Bridge")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("Use the Ampero Control as a wireless footswitch for the Ampero II Stomp through this Mac.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            HStack(spacing: 7) {
                StatusDot(color: bridge.isConnected && midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.5))
                Text(bridge.isConnected && midi.isOutputConnected ? "Bridge active" : "Bridge not ready")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(bridge.isConnected && midi.isOutputConnected ? Palette.green : Palette.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 16)
    }

    private var flowCard: some View {
        Panel(padding: 16) {
            HStack(spacing: 10) {
                flowStep(icon: "slider.horizontal.3", title: "Ampero Control", subtitle: "4 footswitches", active: bridge.isConnected, color: Palette.accent)
                flowArrow
                flowStep(icon: "wave.3.right", title: "Bluetooth LE MIDI", subtitle: bridge.isConnected ? bridge.connectedName : "Pair Mode: hold FS 2+3", active: bridge.isConnected, color: Palette.violet)
                flowArrow
                flowStep(icon: "laptopcomputer", title: "This Mac", subtitle: "Ampero Desk bridge", active: bridge.isConnected, color: Palette.teal)
                flowArrow
                flowStep(icon: "cable.connector", title: "USB MIDI", subtitle: midi.isOutputConnected ? midi.selectedDestinationName : "Connect the Stomp by USB", active: midi.isOutputConnected, color: Palette.green)
                flowArrow
                flowStep(icon: "guitars", title: "Ampero II Stomp", subtitle: "MIDI channel 1", active: midi.isOutputConnected, color: Palette.accent)
            }
        }
    }

    private func flowStep(icon: String, title: String, subtitle: String, active: Bool, color: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? color.opacity(0.18) : Color.white.opacity(0.045))
                    .frame(width: 46, height: 46)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(active ? color : Palette.muted)
            }
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
            Text(subtitle)
                .font(.system(size: 9))
                .foregroundStyle(active ? color : Palette.muted.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity)
    }

    private var flowArrow: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Palette.muted.opacity(0.6))
    }

    // MARK: - Source

    private var sourceCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(title: "1 · Control", subtitle: "Bluetooth MIDI source", icon: "dot.radiowaves.left.and.right")
                    Spacer()
                    if bridge.isConnected {
                        Button("Disconnect") { bridge.disconnect() }
                            .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                    }
                }
                HStack(spacing: 8) {
                    Button {
                        bridge.scan()
                    } label: {
                        Label(bridge.isScanning ? "Scanning…" : "Scan Bluetooth", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.violet, filled: false))
                    .disabled(bridge.isScanning)
                    Toggle("Show all nearby devices", isOn: $bridge.showAllDevices)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                    Spacer()
                }
                HStack(spacing: 7) {
                    StatusDot(color: bridge.isConnected ? Palette.green : (bridge.isScanning ? Palette.violet : Palette.muted.opacity(0.5)))
                    Text(bridge.state)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(bridge.isConnected ? Palette.green : Palette.muted)
                }
                if bridge.isConnected {
                    connectedSource
                } else if bridge.visibleDevices.isEmpty {
                    EmptyHint(icon: "wave.3.right",
                              title: bridge.isScanning ? "Looking for devices…" : "No Bluetooth MIDI device yet",
                              message: "On the Ampero Control, hold footswitches 2 + 3 until the Bluetooth dot flashes. Then press Scan Bluetooth.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(bridge.visibleDevices) { device in
                                HStack(spacing: 10) {
                                    ZStack {
                                        Circle().fill(device.hasMidiService ? Palette.violet.opacity(0.2) : Color.white.opacity(0.06))
                                            .frame(width: 30, height: 30)
                                        Image(systemName: device.hasMidiService ? "wave.3.right" : "dot.radiowaves.left.and.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(device.hasMidiService ? Palette.violet : Palette.muted)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(Palette.text)
                                            .lineLimit(1)
                                        Text(device.hasMidiService ? "BLE MIDI device · \(device.rssi) dBm" : "Nearby device · \(device.rssi) dBm")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Palette.muted)
                                    }
                                    Spacer()
                                    Button("Connect") { bridge.connect(device) }
                                        .buttonStyle(PillButtonStyle(color: Palette.violet, compact: true))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.035)))
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                }
                Text("Tip: the pedal connects to one host at a time. Close the official phone app before you scan here.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.8))
            }
        }
    }

    private var connectedSource: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.violet.opacity(0.18)).frame(width: 42, height: 42)
                    Image(systemName: "wave.3.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.violet)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(bridge.connectedName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Text("Bluetooth LE MIDI input is live")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                Tag(text: "CONNECTED", color: Palette.green)
            }
            HStack(spacing: 18) {
                metric(title: "Messages forwarded", value: "\(bridge.forwardedCount)")
                metric(title: "Last MIDI message", value: bridge.lastMessage.isEmpty ? "—" : bridge.lastMessage)
            }
            Toggle("Forward MIDI to the selected output device", isOn: $bridge.forwardingEnabled)
                .toggleStyle(SmallToggleStyle())
        }
    }

    private func metric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    // MARK: - Target

    private var targetCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(title: "2 · Stomp", subtitle: "USB MIDI output", icon: "cable.connector")
                    Spacer()
                    Button {
                        midi.refresh()
                    } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                }
                Text("The Ampero II Stomp has no Bluetooth. Connect it to this Mac with a USB cable. macOS shows it as a MIDI device.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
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
                .disabled(midi.destinations.isEmpty)
                HStack(spacing: 8) {
                    StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.5))
                    Text(midi.isOutputConnected ? midi.selectedDestinationName : "No MIDI output selected")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(midi.isOutputConnected ? Palette.green : Palette.muted)
                        .lineLimit(1)
                }
                if midi.destinations.isEmpty {
                    EmptyHint(icon: "cable.connector",
                              title: "No MIDI output found",
                              message: "Connect the Stomp by USB. If it is already connected, press Refresh. Close other apps that hold the MIDI port if it stays offline.")
                } else {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.teal)
                        Text("The Stomp accepts Program Change and Control Change on channel 1.")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Ensure the Stomp MIDI Receive Channel is set to 1, or set the same channel in your footswitch messages.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Log

    private var bridgeLog: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionTitle(title: "Bridge log", icon: "list.bullet.rectangle")
                    Spacer()
                    Button("Clear") { bridge.log.removeAll() }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                }
                if bridge.log.isEmpty {
                    Text("Bridge events will appear here.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 14)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            ForEach(bridge.log) { entry in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(entry.direction)
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Palette.violet)
                                        .frame(width: 28, alignment: .leading)
                                    Text(entry.text)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Palette.text.opacity(0.9))
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 110)
                }
            }
        }
    }
}
