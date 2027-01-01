import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject var control: AmperoControlBLE
    @EnvironmentObject var midi: StompMIDI
    @EnvironmentObject var bridge: BLEMidiBridge
    @State private var section: AppSection = .control
    @State private var labOpen = false
    @State private var helpOpen = false
    @StateObject private var library = ToneLibrary()
    @StateObject private var toneSession = Tone3000Session()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            ZStack {
                Palette.background.ignoresSafeArea()
                switch section {
                case .control:
                    ControlView()
                        .environmentObject(control)
                        .environmentObject(midi)
                case .link:
                    LinkView()
                        .environmentObject(control)
                        .environmentObject(midi)
                        .environmentObject(bridge)
                case .stomp:
                    StompView()
                        .environmentObject(midi)
                        .environmentObject(control)
                        .environmentObject(bridge)
                case .bridge:
                    BridgeView()
                        .environmentObject(bridge)
                        .environmentObject(midi)
                case .tone3000:
                    Tone3000View()
                        .environmentObject(library)
                        .environmentObject(toneSession)
                case .library:
                    ToneLibraryView()
                        .environmentObject(library)
                        .environmentObject(midi)
                case .advanced:
                    AdvancedView(openLab: { withAnimation(.easeOut(duration: 0.2)) { labOpen = true } })
                        .environmentObject(midi)
                        .environmentObject(control)
                        .environmentObject(toneSession)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .alert("Write to the Ampero Control?", isPresented: controlWriteShown, presenting: control.pendingWrite) { _ in
                Button("fuck, no", role: .cancel) { control.cancelPendingWrite() }
                Button("fuck, yeah") { control.approvePendingWrite() }
            } message: { pending in
                Text("\(pending.summary)\n\nfuck, yeah = write it now · fuck, no = do not write")
            }
        }
        .overlay {
            if labOpen {
                ZStack(alignment: .leading) {
                    Color.black.opacity(0.45).ignoresSafeArea()
                        .onTapGesture { withAnimation(.easeIn(duration: 0.18)) { labOpen = false } }
                        .transition(.opacity)
                    SignalLabView(onClose: { withAnimation(.easeIn(duration: 0.18)) { labOpen = false } })
                        .environmentObject(midi)
                        .environmentObject(control)
                        .transition(.move(edge: .leading))
                }
            }
        }
        .background(Palette.background)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $helpOpen) {
            HelpView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openAmperoHelp)) { _ in
            helpOpen = true
        }
                    .alert("Save to the Ampero II Stomp?", isPresented: sendPromptShown, presenting: midi.pendingSend) { _ in
                Button("fuck, no", role: .cancel) { midi.cancelPendingSend() }
                Button("fuck, yeah") { midi.approvePendingSend() }
            } message: { pending in
                Text("\(pending.summary)\n\nThis stores the patch on the pedal and replaces the old one. fuck, yeah = save it now · fuck, no = do not save")
            }
        .onAppear {
            // The app delegate asks the Stomp whether unsaved preview edits are open
            // before the app quits.
            (NSApp.delegate as? AppDelegate)?.midi = midi
            // Forward Bluetooth MIDI from the Ampero Control to the Stomp, also
            // when the MIDI Bridge page was not opened yet.
            bridge.onMidiMessage = { [weak midi] message in
                _ = midi?.forwardFromControl(message)
            }
        }
    }

    /// True while a message for the Stomp waits for "fuck, yeah" or "fuck, no".
    private var sendPromptShown: Binding<Bool> {
        Binding(get: { midi.pendingSend != nil }, set: { _ in })
    }

    /// True while a bank write to the Control waits for "fuck, yeah" or "fuck, no".
    private var controlWriteShown: Binding<Bool> {
        Binding(get: { control.pendingWrite != nil }, set: { _ in })
    }

    /// "Intel Mac" or "Apple silicon", from the architecture this build runs on.
    private var archName: String {
        #if arch(arm64)
        return "Apple silicon"
        #else
        return "Intel Mac"
        #endif
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Room for the window controls, then the brand.
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.accent, Palette.accent.opacity(0.58)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 36, height: 36)
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.82))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("AMPERO")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(Palette.text)
                    Text("DESK")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(3.6)
                        .foregroundStyle(Palette.accent)
                }
            }
            .padding(.top, 42)
            .padding(.horizontal, 20)
            .padding(.bottom, 26)

            Text("WORKSPACE")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(Palette.muted.opacity(0.65))
                .padding(.horizontal, 22)
                .padding(.bottom, 8)

            VStack(spacing: 5) {
                ForEach(AppSection.allCases) { item in
                    Button {
                        section = item
                    } label: {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(section == item ? Palette.accent : Color.clear)
                                .frame(width: 3, height: 26)
                            Image(systemName: item.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(section == item ? Palette.accent : Palette.muted)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(section == item ? Palette.text : Palette.text.opacity(0.78))
                                Text(item.subtitle)
                                    .font(.system(size: 9))
                                    .foregroundStyle(Palette.muted.opacity(0.8))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                        .padding(.trailing, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(section == item ? Color.white.opacity(0.055) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            VStack(alignment: .leading, spacing: 9) {
                deviceLine(icon: "slider.horizontal.3", label: "Control", connected: control.isConnected, color: Palette.accent)
                deviceLine(icon: "guitars", label: "Stomp", connected: midi.isOutputConnected, color: Palette.teal)
                deviceLine(icon: "arrow.triangle.swap", label: "Bridge", connected: bridge.isConnected && midi.isOutputConnected, color: Palette.violet)
                Divider().overlay(Palette.stroke).padding(.vertical, 2)
                Text("Ampero Desk \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") · \(archName)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Palette.muted.opacity(0.6))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.035)))
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .frame(width: 224)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.sidebar.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle().fill(Palette.stroke).frame(width: 1)
        }
    }

    private func deviceLine(icon: String, label: String, connected: Bool, color: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(connected ? color : Palette.muted.opacity(0.7))
                .frame(width: 16)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.86))
            Spacer()
            StatusDot(color: connected ? Palette.green : Palette.muted.opacity(0.35))
        }
    }
}
