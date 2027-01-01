import SwiftUI
import AppKit

/// Advanced page: save a backup of all patches and settings.
struct AdvancedView: View {
    var openLab: () -> Void = {}
    @EnvironmentObject var midi: StompMIDI
    @EnvironmentObject var control: AmperoControlBLE
    @EnvironmentObject var toneSession: Tone3000Session
    @State private var keyDraft: String = ""
    @State private var lastFolder: URL?
    @State private var lastResult: String?
    @State private var lastSaved: Int = 0
    @State private var lastTotal: Int = 300
    @State private var lastBanks: Int?
    @State private var showRestore = false
    @StateObject private var updates = UpdateChecker()
    @State private var manualMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                backupCard
                if let lastFolder, !midi.isBackingUp {
                    resultCard(lastFolder)
                }
                restoreCard
                manualCard
                updatesCard
                aboutCard
                tone3000Card
                labCard
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showRestore) {
            RestoreSheet()
                .environmentObject(midi)
                .environmentObject(control)
        }
        .onAppear {
            midi.onBackupFinished = { folder, saved, missing, stopped in
                AmperoBackup.writeManifest(folder: folder, stompSaved: saved, stompTotal: midi.backupTotal,
                                           stompMissing: missing, stompStopped: stopped,
                                           controlBanks: lastBanks, stompNote: midi.backupMessage)
                lastSaved = saved
                lastTotal = midi.backupTotal
                lastResult = midi.backupMessage
                lastFolder = folder
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Advanced")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.text)
            Text("Back up the patches on the Stomp, the Ampero Control banks, and the app settings.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
        }
        .padding(.top, 28)
    }

    private var backupCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Save all patches and settings",
                             subtitle: "One backup folder on this Mac",
                             icon: "externaldrive.badge.checkmark")
                VStack(alignment: .leading, spacing: 7) {
                    line("guitars", "Ampero II Stomp patches", "All 300 patches stored on the pedal (P00-1 to P99-3). The app asks the Stomp for each patch in turn. The Stomp switches to each patch for a moment and goes back to the patch you had when it is done. This reads only: nothing on the pedal is changed. It takes about 3 to 5 minutes.")
                    line("slider.horizontal.3", "Ampero Control banks", "All banks saved in the app, with the name, the four footswitches and the switch settings of each.")
                    line("gearshape", "App settings", "Which bank the Link Pedals map shows, the hidden or shown cards, and the other settings the app stores.")
                }
                if midi.isBackingUp {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(midi.backupDone), total: Double(max(midi.backupTotal, 1)))
                            .tint(Palette.accent)
                        HStack {
                            Text(midi.backupMessage)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Spacer()
                            Button("Stop") { midi.cancelStompBackup() }
                                .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                                .help("Stop the backup and put the Stomp back on the patch it had.")
                        }
                        Text("Keep the USB cable in and the Stomp on. If you stop, the patches copied so far stay in the folder.")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.035)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                } else {
                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            startBackup()
                        } label: { Label("Save all patches & settings", systemImage: "arrow.down.doc.fill") }
                            .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                            .help("Ask where to save, then save all Stomp patches, the Ampero Control banks and the app settings into one dated folder there.")
                        Text("You choose the folder. The app makes a new folder with today's date and time inside it.")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                        Spacer(minLength: 0)
                    }
                }
                if !midi.isOutputConnected {
                    Text("The Ampero II Stomp is not connected. You can still save the Ampero Control banks and the app settings. Connect the Stomp with USB to include its 300 patches.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else if midi.pendingEditCount > 0 {
                    Text("You have unsaved changes on the Stomp. Save or cancel them first: the backup reloads patches and drops unsaved edits.")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let lastResult, !midi.isBackingUp {
                    Text(lastResult)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
            }
        }
    }

    private func resultCard(_ folder: URL) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "Last backup",
                             subtitle: lastSummary,
                             icon: "folder.fill")
                Text(folder.path)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.teal)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
                    } label: { Label("Show in Finder", systemImage: "folder") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                    Text("patches/ holds one .raw file per Stomp patch. manifest.json lists what is inside.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                }
            }
        }
    }

    private var restoreCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "Restore from a backup folder",
                             subtitle: "Put Stomp patches and Ampero Control banks back on the pedals",
                             icon: "arrow.counterclockwise.circle.fill")
                Text("Pick a backup folder that Ampero Desk made. The app shows what is inside: the Stomp patches under patches/ and the Ampero Control banks in ampero-control-banks.json. On restore, each patch and bank goes back to the same number on the pedal. Ampero Desk asks with fuck, yeah / fuck, no before anything is written.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        showRestore = true
                    } label: { Label("Restore from backup…", systemImage: "arrow.counterclockwise.circle.fill") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                        .help("Choose a backup folder and put its Stomp patches and Ampero Control banks back on the pedals. You confirm each restore with fuck, yeah / fuck, no.")
                    Text("Keep the pedals on and the cables in until the restore ends.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var manualCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "User manual",
                             subtitle: "Read the manual or save a copy of the PDF",
                             icon: "book")
                Text("The manual explains every page of Ampero Desk in simple words: the Ampero Control, the Ampero II Stomp, Link Pedals, MIDI Bridge, Tone3000, My Library, backup, restore and updates. It also has safety notes and answers to common problems.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        openManual()
                    } label: { Label("Open the manual", systemImage: "book") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                        .help("Open the Ampero Desk user manual PDF in Preview.")
                    Button {
                        saveManual()
                    } label: { Label("Save a copy…", systemImage: "arrow.down.doc") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                        .help("Save the user manual PDF to a folder you choose, for example to print it or to read it on another device.")
                    Text("PDF · about 8 pages")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                    Spacer(minLength: 0)
                }
                if let manualMessage {
                    Text(manualMessage)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        }
    }

    /// The manual PDF that ships inside the app bundle.
    private var manualURL: URL? {
        Bundle.main.url(forResource: "UserManual", withExtension: "pdf")
    }

    private func openManual() {
        guard let url = manualURL else {
            manualMessage = "This build of the app has no manual file inside it. Build the app with Scripts/build-app.sh to include it."
            return
        }
        manualMessage = nil
        NSWorkspace.shared.open(url)
    }

    private func saveManual() {
        guard let source = manualURL else {
            manualMessage = "This build of the app has no manual file inside it. Build the app with Scripts/build-app.sh to include it."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Save the Ampero Desk user manual"
        panel.message = "Choose where to save the manual PDF."
        panel.prompt = "Save manual"
        panel.nameFieldStringValue = "Ampero Desk User Manual.pdf"
        panel.allowedFileTypes = ["pdf"]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let target = panel.url else { return }
        do {
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            try FileManager.default.copyItem(at: source, to: target)
            manualMessage = "Saved the manual to \(target.path)"
            NSWorkspace.shared.activateFileViewerSelecting([target])
        } catch {
            manualMessage = "Could not save the manual: \(error.localizedDescription)"
        }
    }

    private var updatesCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "App updates",
                             subtitle: "Check GitHub for a newer version of Ampero Desk",
                             icon: "arrow.triangle.2.circlepath")
                Text("This is Ampero Desk \(updates.currentVersion). The app asks GitHub for the latest release and compares the version numbers. It only reads: nothing on the pedals changes.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        updates.check()
                    } label: { Label("Check for updates", systemImage: "arrow.triangle.2.circlepath") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                        .disabled(isChecking)
                        .help("Ask GitHub for the latest release of Ampero Desk and compare it with this version.")
                    if isChecking {
                        ProgressView().controlSize(.small)
                    }
                    Spacer(minLength: 0)
                }
                switch updates.state {
                case .idle:
                    EmptyView()
                case .checking:
                    Text("Asking GitHub…")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                case .upToDate(let message):
                    Text(message)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.green)
                case .failed(let message):
                    Text(message)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                case .available(let release):
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ampero Desk \(release.version) is out. You have \(updates.currentVersion).")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.green)
                        if !release.notes.isEmpty {
                            Text(release.notes)
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        if let target = release.downloadURL ?? release.pageURL {
                            Button {
                                NSWorkspace.shared.open(target)
                            } label: { Label("Open the download page", systemImage: "safari") }
                                .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                                .help("Open the release page in your browser. Download the new version, open the disk image and drag Ampero Desk onto Applications.")
                        }
                        Text("Open the disk image, drag Ampero Desk onto Applications and say Replace. Your patches, banks and settings stay.")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Divider().overlay(Palette.stroke).padding(.vertical, 2)
                Text("The app only reads the release list from GitHub. It never sends your patches, banks or settings anywhere.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var isChecking: Bool {
        if case .checking = updates.state { return true }
        return false
    }

    private var aboutCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "What a backup and restore do not do", subtitle: "Read this before you count on it", icon: "info.circle")
                Text("Restore puts the Stomp patches and the Ampero Control banks back on the pedals. It does not put back the app settings, the tones in My Library, the NAM slots on the Stomp or the Global settings. Keep the folder safe: use Show in Finder and copy it to a USB drive or another computer.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("The Stomp sends a patch only when it loads it, so the backup switches through every patch. If the Stomp is mid-edit, save or cancel first. The Ampero Control bank write is experimental: check the pedal after a restore.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Ask the user where the backup should go. Returns the chosen folder, or
    /// nil when the user cancels.
    private func chooseBackupFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Where should the backup go?"
        panel.message = "Choose a folder for the backup. Ampero Desk makes a new folder in it with today's date and time."
        panel.prompt = "Save backup here"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        // Start at the folder used last time, or at Documents.
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        if let last = UserDefaults.standard.url(forKey: "backupLastFolder"), FileManager.default.fileExists(atPath: last.path) {
            panel.directoryURL = last
        } else if FileManager.default.fileExists(atPath: AmperoBackup.baseFolder.path) {
            panel.directoryURL = AmperoBackup.baseFolder
        } else {
            panel.directoryURL = docs
        }
        guard panel.runModal() == .OK, let parent = panel.url else { return nil }
        UserDefaults.standard.set(parent, forKey: "backupLastFolder")
        return parent
    }

    private var lastSummary: String {
        let banks = lastBanks.map { "\($0) Ampero Control banks" } ?? "Ampero Control banks"
        return lastSaved > 0 ? "\(lastSaved) of \(lastTotal) Stomp patches · \(banks) · settings" : "\(banks) · settings"
    }

    // MARK: - Hidden MIDI signal lab door

    private var labCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "flask")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Text("For the mad scientist: a side panel with every MIDI signal the app knows, with switches, sliders and raw bytes.")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                openLab()
            } label: { Label("Open the MIDI Signal Lab", systemImage: "flask.fill") }
                .buttonStyle(PillButtonStyle(color: Palette.violet, filled: false, compact: true))
                .help("Hidden panel: every Stomp Control Change, Program Change and raw MIDI bytes, sent by hand. No prompt: what you press goes out at once.")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.02)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }

    // MARK: - Tone3000 account and API

    private var tone3000Card: some View {
        Panel {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "Tone3000",
                             subtitle: "Website needs no key · API library needs your publishable key",
                             icon: "globe")
                Text("The Tone3000 page in this app is the real tone3000.com website. You do not need an API key, a developer account or any setup to use it. You only need a normal Tone3000 account (free) and you log in on the page, the same way you log in on the website in Safari.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.text.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 7) {
                    step(1, "Open Tone3000 from the left sidebar.")
                    step(2, "Press the account icon (top right of the page) and log in with your Tone3000 email and password, or with Google.")
                    step(3, "Search or browse a tone. Open the tone and press its download button for the NAM model.")
                    step(4, "The .nam file (or a ZIP with NAM models) is saved into My Library. No Downloads folder, no extra step.")
                }
                HStack(spacing: 10) {
                    Button {
                        if let url = URL(string: "https://www.tone3000.com") { NSWorkspace.shared.open(url) }
                    } label: { Label("Open tone3000.com", systemImage: "safari") }
                        .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
                        .help("Open the Tone3000 website in Safari, for example to make an account.")
                    Button {
                        if let url = URL(string: "https://www.tone3000.com/api") { NSWorkspace.shared.open(url) }
                    } label: { Label("Open the Tone3000 API page", systemImage: "key") }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .help("The Tone3000 developer API page. Only needed if you write your own tools that talk to Tone3000.")
                }
                Divider().overlay(Palette.stroke).padding(.vertical, 2)
                Text("Search Tone3000 inside the app (optional): API library")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text("The Tone3000 page has an API library side. It searches and downloads tones without the website. It needs a Tone3000 developer sign-in. These are the steps:")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 7) {
                    step(1, "Make a free account at tone3000.com, then open tone3000.com/settings and create an API application. Copy the Publishable Key (client ID). Do not put the Secret Key in this app: the app does not need it and never asks for it.")
                    step(2, "Paste the Publishable Key in the box below and press Save key.")
                    step(3, "Press Sign in with Tone3000. The app shows a short code. Press Open Tone3000 sign-in page, check the code is shown there (it is pre-filled) and approve. The browser can be the one inside this app or Safari.")
                    step(4, "Come back. The card says Signed in. Open Tone3000 from the left sidebar and choose API library above the search results. Search, then press Download NAM: the model is saved into My Library.")
                }
                HStack(spacing: 8) {
                    TextField("Tone3000 publishable key (t3k_pub_…)", text: $keyDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.background))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                        .frame(maxWidth: 360)
                    Button("Save key") {
                        let clean = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        if toneSession.clientKey.trimmingCharacters(in: .whitespacesAndNewlines) != clean {
                            toneSession.clientKey = clean
                            toneSession.status = clean.isEmpty ? "Key removed." : "Key saved on this Mac."
                        }
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines) == toneSession.clientKey.trimmingCharacters(in: .whitespacesAndNewlines))
                    Button("Clear") {
                        keyDraft = ""
                        toneSession.clientKey = ""
                        toneSession.status = "Key removed."
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    .disabled(keyDraft.isEmpty && toneSession.clientKey.isEmpty)
                }
                .onAppear { keyDraft = toneSession.clientKey }

                // Sign-in state
                HStack(spacing: 8) {
                    Image(systemName: toneSession.isSignedIn ? "checkmark.circle.fill" : "person.crop.circle")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(toneSession.isSignedIn ? Palette.green : Palette.muted)
                    Text(toneSession.isSignedIn ? "Signed in to Tone3000." : (toneSession.keyIsSet ? "Key saved. Not signed in yet." : "No key saved yet."))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Spacer(minLength: 0)
                    if toneSession.isSignedIn {
                        Button("Sign out") { toneSession.signOut() }
                            .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    } else if toneSession.isSigningIn {
                        if let code = toneSession.userCode {
                            Text(code)
                                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                                .foregroundStyle(Palette.accent)
                                .textSelection(.enabled)
                        }
                        if let link = toneSession.verifyURL, let url = URL(string: link) {
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: { Label("Open Tone3000 sign-in page", systemImage: "safari") }
                                .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                        }
                        Button("Cancel") {
                            toneSession.signOut()
                        }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    } else {
                        Button {
                            toneSession.clientKey = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            toneSession.startSignIn()
                        } label: { Label("Sign in with Tone3000", systemImage: "person.badge.key") }
                            .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                            .disabled(!toneSession.keyIsSet && keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if !toneSession.status.isEmpty {
                    Text(toneSession.status)
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                Text("The publishable key, the sign-in token and the refresh token are stored only on this Mac, in the app's own settings. Tone3000 can cancel the key at any time. Tone3000 asks apps to use their own sign-in and says full library search through the API is heavily rate-limited; the API library is for personal use, not for shipping a key with an app. Testing a tone on the Stomp still needs the NAM upload, which is not built yet: downloaded tones wait in My Library.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number)")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(Palette.background)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Palette.accent))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Palette.text.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func line(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(text)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func startBackup() {
        let parent = chooseBackupFolder()
        guard let parent else { return }
        let folder = AmperoBackup.newFolder(in: parent)
        let banks = AmperoBackup.writeControlBanks(to: folder)
        lastBanks = banks
        AmperoBackup.writeSettings(to: folder)
        AmperoBackup.writeCurrentStompPatch(to: folder, midi: midi)
        lastFolder = folder
        lastResult = nil
        lastSaved = 0
        lastTotal = midi.backupTotal
        if midi.isOutputConnected {
            let started = midi.startStompBackup(to: folder)
            if !started {
                let note = midi.backupMessage
                AmperoBackup.writeManifest(folder: folder, stompSaved: 0, stompTotal: 300, stompMissing: [],
                                           stompStopped: false, controlBanks: banks, stompNote: note)
                lastResult = "Saved the Ampero Control banks and the app settings. No Stomp patches: \(note)"
            }
        } else {
            let note = "The Ampero II Stomp was not connected. No Stomp patches were saved."
            AmperoBackup.writeManifest(folder: folder, stompSaved: 0, stompTotal: 300, stompMissing: [],
                                       stompStopped: false, controlBanks: banks, stompNote: note)
            lastResult = "Saved the Ampero Control banks and the app settings. No Stomp patches: the Stomp is not connected."
        }
    }
}
