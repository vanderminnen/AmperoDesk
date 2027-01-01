import SwiftUI
import AppKit

extension Notification.Name {
    /// Posted by the Help menu ("Ampero Desk Help") to open the help window.
    static let openAmperoHelp = Notification.Name("openAmperoHelp")
}

/// One topic of the quick help: a short title and a list of steps.
struct HelpTopic: Identifiable {
    struct Step: Identifiable {
        let id = UUID()
        let title: String
        let text: String
    }

    let id: String
    let title: String
    let icon: String
    let intro: String
    let steps: [Step]
    /// Small warning shown at the end of the topic, when needed.
    var note: String? = nil

    static let all: [HelpTopic] = [
        HelpTopic(
            id: "start", title: "Start here", icon: "sparkles",
            intro: "Ampero Desk sets up the Hotone Ampero Control (Bluetooth) and the Ampero II Stomp (USB). Pick a page in the left sidebar. The three dots at the bottom of the sidebar show what is connected.",
            steps: [
                .init(title: "Control", text: "Connect the Ampero Control with Bluetooth, then edit its 100 banks and four footswitches."),
                .init(title: "Link Pedals", text: "Use the Control switches to change things on the Stomp. Ready-made setups fill all four switches for you."),
                .init(title: "Stomp", text: "Edit the current patch on the Ampero II Stomp with a USB cable, then push it to the pedal."),
                .init(title: "Bridge", text: "Send MIDI from the Control (Bluetooth) to the Stomp (USB), with the Mac in the middle."),
                .init(title: "Tone3000 / My Library", text: "Download NAM tones into My Library and keep them on this Mac."),
                .init(title: "Advanced", text: "Back up and restore patches, check for app updates, and open or save this manual."),
                .init(title: "You are safe to look", text: "The app reads from the pedals when you press a button. Before it writes to a pedal, it asks fuck, yeah / fuck, no. Choose fuck, no to do nothing.")
            ]
        ),
        HelpTopic(
            id: "control", title: "Ampero Control", icon: "slider.horizontal.3",
            intro: "Edit the banks of the Ampero Control over Bluetooth. You can edit without a pedal; the banks stay on this Mac until you write them.",
            steps: [
                .init(title: "Connect", text: "Turn the Control on. Hold footswitches 2 and 3 until the Bluetooth light flashes. Press Scan Bluetooth and pick your Control."),
                .init(title: "Suggested setups", text: "Pick a setup at the top of the page, for example Easy patch setup or Scenes 1–4, and press Build this bank. The app fills all four footswitches."),
                .init(title: "Pick the path", text: "Under a setup, choose how the Control reaches the Stomp: MIDI jack, Bluetooth or USB."),
                .init(title: "Match the patch", text: "Connect the Stomp with USB, open the Stomp page and press Read name. The app copies the open patch onto the four Control switches."),
                .init(title: "Edit a bank", text: "Use the arrows to pick a bank. Type a name and a note. Press a footswitch to open it."),
                .init(title: "Footswitch", text: "Pick Single, Toggle, Momentary or Hold. Press Add message to add a CC or PC message with its channel, number and value. Pick where it is sent: Bluetooth, USB or MIDI."),
                .init(title: "Read and write", text: "Read from pedal loads a bank from the Control. Write to pedal saves the bank on the Control after the fuck, yeah / fuck, no prompt.")
            ],
            note: "Only one app can be connected to the Control at a time. The bank write is experimental: check the pedal after a write."
        ),
        HelpTopic(
            id: "link", title: "Link Pedals", icon: "point.topleft.down.curvedto.point.bottomright.up",
            intro: "Link Pedals shows all seven footswitches, the three on the Stomp and the four on the Control, and what each one does.",
            steps: [
                .init(title: "How the switches connect", text: "Read the map to see the task on each switch."),
                .init(title: "Footswitch wizard", text: "Pick a switch, choose a task, and the wizard writes the right MIDI message for you. Examples: change patch, change scene, turn an effect on or off, use the looper, tap tempo, open the tuner."),
                .init(title: "Change the order", text: "Use the arrows next to a switch to move it up or down."),
                .init(title: "Send it", text: "Write to pedal saves the bank on the Control. You confirm with fuck, yeah / fuck, no.")
            ]
        ),
        HelpTopic(
            id: "stomp", title: "Ampero II Stomp", icon: "guitars",
            intro: "Connect the Stomp to the Mac with a USB cable and turn it on. The page shows the current patch when the Stomp is connected.",
            steps: [
                .init(title: "Patches", text: "The Stomp has 300 patches, P00-1 to P99-3. Press a patch in the grid to load it on the pedal. Use Bank − / Bank + and Patch − / Patch + to step through them."),
                .init(title: "Edit the patch", text: "Change a setting and the app sends it to the Stomp right away. The Stomp holds it in its edit buffer until you save."),
                .init(title: "Push to Ampero II Stomp", text: "Press Push to Ampero II Stomp and confirm with fuck, yeah to store the patch in its slot. fuck, no leaves the pedal as it is."),
                .init(title: "Undo and Redo", text: "Step back and forward through your changes. Cancel drops the unsaved changes and loads the patch from the Stomp again."),
                .init(title: "Undo after a restart", text: "The undo list is kept on this Mac. Load the same patch (same number and same name) and the list comes back. A different patch, a save or a new patch drops it."),
                .init(title: "Cards on the page", text: "FX chain, Scenes & unit mode, NAM slots, Looper, Tuning & utility, Drum machine and Ampero II Stomp footswitches. Under Global settings you change options for the whole Stomp.")
            ],
            note: "The app warns you before quit when there are unsaved changes on the Stomp. If the Stomp page is empty, check the USB cable, turn the Stomp off and on, and press Refresh."
        ),
        HelpTopic(
            id: "bridge", title: "MIDI Bridge", icon: "arrow.triangle.swap",
            intro: "MIDI Bridge sends the messages of the Control to the Stomp, with the Mac in the middle.",
            steps: [
                .init(title: "1 · Control", text: "Connect the Ampero Control over Bluetooth on the Control page. Then pick it here as the source."),
                .init(title: "2 · Stomp", text: "Connect the Stomp over USB. Open the Stomp page once so the app finds it, then pick it as the output."),
                .init(title: "Start the bridge", text: "Start the bridge and press a switch on the Control. The Bridge log shows each message that passes through.")
            ],
            note: "Do not edit the Control and run the bridge at the same time. Only one app can be connected to the Control."
        ),
        HelpTopic(
            id: "tones", title: "Tone3000 & My Library", icon: "globe",
            intro: "Get NAM tones from tone3000.com and keep them on this Mac.",
            steps: [
                .init(title: "Log in on the page", text: "Open Tone3000 in the sidebar. It is the real tone3000.com website. Log in there with your normal account. No key is needed for the website."),
                .init(title: "Download a tone", text: "Open a tone and press its download button for the NAM model. The .nam file or ZIP goes to My Library."),
                .init(title: "My Library", text: "My Library lists the tones saved on this Mac. Open a tone to use it in a NAM slot on the Stomp page."),
                .init(title: "API library (optional)", text: "For the search inside the app, make a free Tone3000 developer key. Paste the Publishable Key in Advanced › Tone3000, press Save key, then Sign in with Tone3000 and approve the short code. Never paste the Secret Key.")
            ]
        ),
        HelpTopic(
            id: "backup", title: "Backup & Restore", icon: "externaldrive.badge.checkmark",
            intro: "Keep a safe copy of the Stomp patches and the Control banks, and put them back when you need them.",
            steps: [
                .init(title: "Backup", text: "On the Advanced page press Save all patches & settings and pick a folder. The app makes a dated folder there. Stomp patches take about 3 to 5 minutes because the Stomp sends a patch only when it loads it."),
                .init(title: "Stop a backup", text: "Press Stop during a backup. The patches copied so far stay in the folder."),
                .init(title: "Restore", text: "Press Restore from backup…, pick a backup folder, look at what is inside, pick what to put back, then press Restore… and confirm with fuck, yeah."),
                .init(title: "Keep the pedals on", text: "Do not unplug a pedal or close the app while a backup or restore runs. When the restore ends, the Stomp goes back to the patch it had."),
                .init(title: "What is not in a backup", text: "My Library tones, NAM slots on the Stomp and the Global settings are not in the backup. Copy the backup folder to a USB drive or another computer.")
            ],
            note: "The Control bank write during a restore is experimental. Check the pedal after a restore."
        ),
        HelpTopic(
            id: "updates", title: "Updates & Manual", icon: "arrow.triangle.2.circlepath",
            intro: "Keep the app current and take the manual with you.",
            steps: [
                .init(title: "Check for updates", text: "On the Advanced page press Check for updates in the App updates card. The app reads the latest release from GitHub and compares the version."),
                .init(title: "Newer version", text: "Press Open the download page, download the disk image, open it and drag Ampero Desk onto Applications. Say Replace. Your patches, banks and settings stay."),
                .init(title: "User manual", text: "Open the manual in the Help menu or on the Advanced page. Save a copy… puts the PDF in a folder you choose."),
                .init(title: "Privacy", text: "The update check only reads the release list from GitHub. The app never sends your patches, banks, tones or settings anywhere.")
            ]
        ),
        HelpTopic(
            id: "problems", title: "Problems", icon: "wrench.and.screwdriver",
            intro: "Short answers to things that can go wrong.",
            steps: [
                .init(title: "The Control is not in the Bluetooth list", text: "Hold footswitches 2 and 3 until the Bluetooth light flashes. Close other apps that use the Control. Press Scan Bluetooth again."),
                .init(title: "The Stomp page stays empty", text: "Check the USB cable. Turn the Stomp off and on. Press Refresh. Close other apps that use the Stomp."),
                .init(title: "My edit is not saved", text: "Press Push to Ampero II Stomp and confirm with fuck, yeah. The patch is stored in its slot."),
                .init(title: "The undo list is empty after a restart", text: "Load the same patch (same number and same name). The undo list comes back only on the patch you edited."),
                .init(title: "The update check shows an error", text: "Check the internet connection and try again. A 403 message often means a short GitHub rate limit. A 404 message means GitHub has no release yet."),
                .init(title: "macOS blocks the app", text: "Open System Settings › Privacy & Security and press Open Anyway."),
                .init(title: "macOS asks for Bluetooth after an update", text: "Say yes. macOS ties the Bluetooth permission to the app's signature.")
            ]
        )
    ]
}

/// The help window, opened from the Help menu ("Ampero Desk Help").
struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var topic: HelpTopic = HelpTopic.all[0]
    @State private var manualMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Palette.stroke)
            HStack(spacing: 0) {
                topicList
                Divider().overlay(Palette.stroke)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(topic.title)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(Palette.text)
                        Text(topic.intro)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(Array(topic.steps.enumerated()), id: \.element.id) { index, step in
                            stepRow(index + 1, step)
                        }
                        if let note = topic.note {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Palette.accent)
                                    .frame(width: 18)
                                Text(note)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Palette.text.opacity(0.92))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.accent.opacity(0.10)))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.accent.opacity(0.35), lineWidth: 1))
                        }
                        HStack(spacing: 10) {
                            Button {
                                openManual()
                            } label: { Label("Open the full manual (PDF)", systemImage: "book") }
                                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                            Button {
                                saveManual()
                            } label: { Label("Save a copy…", systemImage: "arrow.down.doc") }
                                .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 4)
                        if let manualMessage {
                            Text(manualMessage)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(width: 900, height: 620)
        .background(Palette.background)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "questionmark.circle.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ampero Desk Help")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("Quick guide: pick a topic on the left")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            Button("Close") { dismiss() }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var topicList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(HelpTopic.all) { item in
                    Button {
                        topic = item
                    } label: {
                        HStack(spacing: 9) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(topic.id == item.id ? Palette.accent : Color.clear)
                                .frame(width: 3, height: 22)
                            Image(systemName: item.icon)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(topic.id == item.id ? Palette.accent : Palette.muted)
                                .frame(width: 18)
                            Text(item.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(topic.id == item.id ? Palette.text : Palette.text.opacity(0.78))
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 6)
                        .padding(.trailing, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(topic.id == item.id ? Color.white.opacity(0.055) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
        .frame(width: 210)
    }

    private func stepRow(_ number: Int, _ step: HelpTopic.Step) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Palette.background)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Palette.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(step.text)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    private func openManual() {
        if UserManual.open() {
            manualMessage = nil
        } else {
            manualMessage = "This build of the app has no manual file inside it. Build the app with Scripts/build-app.sh to include it."
        }
    }

    private func saveManual() {
        guard let result = UserManual.saveCopy() else { return }
        switch result {
        case .success(let url):
            manualMessage = "Saved the manual to \(url.path)"
        case .failure(let error):
            manualMessage = "Could not save the manual: \(error.localizedDescription)"
        }
    }
}
