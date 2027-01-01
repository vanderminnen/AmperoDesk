import SwiftUI
import AppKit

/// One Stomp patch from a backup folder: the slot number (0...299) and the
/// patch data (5068 bytes), the same bytes the Stomp sent during the backup.
struct BackupPatch: Identifiable {
    let index: Int
    let raw: [UInt8]
    var id: Int { index }
    /// "P00-1" ... "P99-3", the name the backup folder uses.
    var label: String { String(format: "P%02d-%d", index / 3, index % 3 + 1) }
}

/// What one backup folder holds: the Stomp patches, the Ampero Control banks
/// and anything that was skipped. Loading only reads files.
struct BackupContents {
    let folder: URL
    var savedAt: Date?
    var patches: [BackupPatch] = []
    /// File names under patches/ that are not usable patch files.
    var skippedPatches: [String] = []
    var banks: [ControlBank] = []
    /// Set when ampero-control-banks.json is there but cannot be read.
    var banksNote: String?

    var isEmpty: Bool { patches.isEmpty && banks.isEmpty }

    /// Read a backup folder: patches/Pxx-y.raw and ampero-control-banks.json.
    static func load(folder: URL) -> BackupContents {
        var result = BackupContents(folder: folder)
        // The date the backup was made, from manifest.json when it is there.
        if let data = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = object["savedAt"] as? String {
            result.savedAt = ISO8601DateFormatter().date(from: text)
        }
        // Stomp patches: one .raw file per patch, named like P05-2.raw.
        let patchesFolder = folder.appendingPathComponent("patches", isDirectory: true)
        if let names = try? FileManager.default.contentsOfDirectory(atPath: patchesFolder.path) {
            for name in names.sorted() {
                guard name.lowercased().hasSuffix(".raw") else { continue }
                let stem = String(name.dropLast(4))
                guard let index = patchIndex(stem),
                      let data = try? Data(contentsOf: patchesFolder.appendingPathComponent(name)),
                      looksLikePatch([UInt8](data)) else {
                    result.skippedPatches.append(name)
                    continue
                }
                result.patches.append(BackupPatch(index: index, raw: [UInt8](data)))
            }
            result.patches.sort { $0.index < $1.index }
        }
        // Ampero Control banks: the app's own bank file, copied by the backup.
        let banksURL = folder.appendingPathComponent("ampero-control-banks.json")
        if FileManager.default.fileExists(atPath: banksURL.path) {
            struct BankFile: Decodable { var banks: [ControlBank] }
            if let data = try? Data(contentsOf: banksURL),
               let file = try? JSONDecoder().decode(BankFile.self, from: data) {
                result.banks = file.banks
                    .filter { (0..<100).contains($0.index) }
                    .sorted { $0.index < $1.index }
            } else {
                result.banksNote = "ampero-control-banks.json is there but cannot be read."
            }
        }
        return result
    }

    /// "P05-2" → patch index 5 * 3 + 1 = 16. nil for any other name.
    static func patchIndex(_ stem: String) -> Int? {
        let parts = stem.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts[0].first == "P", parts[0].count == 3,
              parts[1].count == 1,
              let bank = Int(parts[0].dropFirst()),
              let slot = Int(parts[1]),
              (0..<100).contains(bank), (1...3).contains(slot) else { return nil }
        return bank * 3 + slot - 1
    }

    /// A usable patch file: 5068 bytes with a patch name (printable text) at 0x1E.
    static func looksLikePatch(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 5068 else { return false }
        return bytes[0x1E..<0x3E].contains { $0 >= 0x20 && $0 < 0x7F }
    }
}

/// Sheet: put Stomp patches and Ampero Control banks from a backup folder back
/// on the pedals. Nothing is written until the user presses "fuck, yeah".
struct RestoreSheet: View {
    @EnvironmentObject var midi: StompMIDI
    @EnvironmentObject var control: AmperoControlBLE
    @Environment(\.dismiss) private var dismiss

    private enum Step: Equatable { case idle, stomp, control, done }

    @State private var contents: BackupContents?
    @State private var loading = false
    @State private var restorePatches = true
    @State private var restoreBanks = true
    @State private var showConfirm = false
    @State private var step: Step = .idle
    @State private var stompResult = ""
    @State private var bankResult = ""
    @State private var startError: String?

    private var running: Bool { step == .stomp || step == .control }

    private var wantsPatches: Bool { restorePatches && !(contents?.patches.isEmpty ?? true) }
    private var wantsBanks: Bool { restoreBanks && !(contents?.banks.isEmpty ?? true) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            folderCard
            if loading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Reading the backup folder…")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                }
            }
            if let contents {
                if contents.isEmpty {
                    Text("This folder holds no Stomp patches and no Ampero Control banks. Pick a backup folder that Ampero Desk made (it holds patches/ and ampero-control-banks.json).")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.panel))
                } else {
                    contentsCard(contents)
                    choicesCard(contents)
                }
            }
            if running { progressCard }
            if step == .done { resultCard }
            footer
        }
        .padding(22)
        .frame(width: 760, alignment: .leading)
        .background(Palette.background)
        .alert("Restore from backup?", isPresented: $showConfirm) {
            Button("fuck, no", role: .cancel) { }
            Button("fuck, yeah") { runRestore() }
        } message: {
            Text(confirmText)
        }
        .onChange(of: midi.isRestoring) { now in
            // The Stomp part ended (done or stopped): go on with the Control banks.
            if !now && step == .stomp {
                stompResult = midi.restoreMessage
                if let contents, wantsBanks {
                    startBanks(contents)
                } else {
                    step = .done
                }
            }
        }
        .onChange(of: control.isRestoringBanks) { now in
            if !now && step == .control {
                bankResult = control.bankRestoreMessage
                step = .done
            }
        }
    }

    // MARK: - Header and folder

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Restore from a backup folder")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.text)
            Text("Put the Ampero II Stomp patches and the Ampero Control banks from a backup back on the pedals. Each patch and bank replaces the one with the same number on the pedal. Ampero Desk asks with fuck, yeah / fuck, no before anything is written.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var folderCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.teal)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(contents.map { $0.folder.lastPathComponent } ?? "No backup folder picked")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(contents == nil ? Palette.muted : Palette.text)
                            .lineLimit(1)
                        if let contents {
                            Text(folderDetail(contents))
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 10)
                    Button {
                        chooseFolder()
                    } label: { Label(contents == nil ? "Choose backup folder…" : "Choose another folder…", systemImage: "folder") }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: contents == nil, compact: true))
                        .disabled(running || loading)
                }
            }
        }
    }

    private func folderDetail(_ contents: BackupContents) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        if let date = contents.savedAt { return "Backup from \(formatter.string(from: date)) · \(contents.folder.path)" }
        return contents.folder.path
    }

    // MARK: - What is inside

    private func contentsCard(_ contents: BackupContents) -> some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "What this backup holds", subtitle: "Read from the folder. Nothing is written yet.", icon: "doc.text.magnifyingglass")
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "guitars")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        if contents.patches.isEmpty {
                            Text("Stomp patches: none in this folder")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        } else {
                            let first = contents.patches.first?.label ?? ""
                            let last = contents.patches.last?.label ?? ""
                            Text("Stomp patches: \(contents.patches.count) file\(contents.patches.count == 1 ? "" : "s"), \(first) … \(last)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Text("Each file goes back to the patch with the same number on the Stomp. Patches without a file in this folder are not touched.")
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !contents.skippedPatches.isEmpty {
                            Text("\(contents.skippedPatches.count) file\(contents.skippedPatches.count == 1 ? "" : "s") under patches/ skipped (not a patch file): \(contents.skippedPatches.prefix(4).joined(separator: ", "))\(contents.skippedPatches.count > 4 ? ", …" : "")")
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.accent)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.violet)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        if contents.banks.isEmpty {
                            Text(contents.banksNote ?? "Ampero Control banks: none in this folder")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(contents.banksNote == nil ? Palette.muted : Palette.accent)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("Ampero Control banks: \(contents.banks.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.text)
                            Text(bankList(contents.banks))
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func bankList(_ banks: [ControlBank]) -> String {
        let shown = banks.prefix(6).map { "bank \($0.index + 1) · \($0.name.isEmpty ? "No name" : $0.name)" }
        let rest = banks.count - shown.count
        return shown.joined(separator: ", ") + (rest > 0 ? ", + \(rest) more" : "")
    }

    private func choicesCard(_ contents: BackupContents) -> some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(title: "What to put back", subtitle: "Pick what goes to the pedals", icon: "checklist")
                Toggle(isOn: $restorePatches) {
                    HStack(spacing: 8) {
                        Text("Stomp patches (\(contents.patches.count))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(contents.patches.isEmpty ? Palette.muted : Palette.text)
                        pedalState(midi.isOutputConnected, on: "Stomp connected", off: "Stomp not connected")
                    }
                }
                .toggleStyle(.checkbox)
                .disabled(contents.patches.isEmpty || running || step == .stomp)
                Toggle(isOn: $restoreBanks) {
                    HStack(spacing: 8) {
                        Text("Ampero Control banks (\(contents.banks.count))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(contents.banks.isEmpty ? Palette.muted : Palette.text)
                        pedalState(control.isConnected, on: "Control connected", off: "Control not connected")
                    }
                }
                .toggleStyle(.checkbox)
                .disabled(contents.banks.isEmpty || running)
                if contents.patches.isEmpty == false && midi.pendingEditCount > 0 {
                    Text("The Stomp has \(midi.pendingEditCount) unsaved change\(midi.pendingEditCount == 1 ? "" : "s"). Save or cancel them on the Ampero II Stomp page first: a restore reloads patches and drops unsaved edits.")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if contents.banks.isEmpty == false {
                    Text("The Ampero Control bank write is experimental. After the restore, press Read from pedal on the Ampero Control page to check a bank, and check the footswitches on the pedal.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func pedalState(_ connected: Bool, on: String, off: String) -> some View {
        HStack(spacing: 5) {
            StatusDot(color: connected ? Palette.green : Palette.muted.opacity(0.5))
            Text(connected ? on : off)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(connected ? Palette.green : Palette.muted)
        }
    }

    // MARK: - Progress and result

    private var progressCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 7) {
                if step == .stomp {
                    ProgressView(value: Double(midi.restoreDone), total: Double(max(midi.restoreTotal, 1)))
                        .tint(Palette.accent)
                    HStack(alignment: .top, spacing: 10) {
                        Text(midi.restoreMessage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text("\(midi.restoreDone) of \(midi.restoreTotal)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                        Button("Stop") { midi.cancelStompRestore() }
                            .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                            .help("Stop the restore. Patches written before stay on the Stomp.")
                    }
                } else if step == .control {
                    ProgressView(value: Double(control.bankRestoreDone), total: Double(max(control.bankRestoreTotal, 1)))
                        .tint(Palette.violet)
                    HStack(alignment: .top, spacing: 10) {
                        Text(control.bankRestoreMessage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text("\(control.bankRestoreDone) of \(control.bankRestoreTotal)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                        Button("Stop") { control.stopBankRestore() }
                            .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                            .help("Stop the restore. Banks written before stay on the Ampero Control.")
                    }
                }
                Text("Keep the pedals on and the cables in until the restore ends.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    private var resultCard: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(title: "Restore finished", subtitle: "What happened on the pedals", icon: "checkmark.seal.fill")
                if let startError {
                    Text(startError)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !stompResult.isEmpty {
                    Text(stompResult)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !bankResult.isEmpty {
                    Text(bankResult)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !midi.restoreFailed.isEmpty {
                    Text("Patches the Stomp did not take: \(midi.restoreFailed.map { String(format: "P%02d-%d", $0 / 3, $0 % 3 + 1) }.joined(separator: ", "))")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Footer

    private var canRestore: Bool {
        guard let contents, !contents.isEmpty, step == .idle || step == .done, !loading, !running else { return false }
        guard wantsPatches || wantsBanks else { return false }
        if wantsPatches {
            guard midi.isOutputConnected, midi.pendingEditCount == 0, !midi.isBackingUp, !midi.namUploading, midi.pendingSend == nil else { return false }
        }
        if wantsBanks {
            guard control.isConnected, !control.isBusy, control.pendingWrite == nil else { return false }
        }
        return true
    }

    private var blockReason: String? {
        guard let contents else { return "Choose a backup folder first." }
        if contents.isEmpty { return nil }
        if !wantsPatches && !wantsBanks { return "Pick at least one thing to put back." }
        if wantsPatches {
            if !midi.isOutputConnected { return "Connect the Ampero II Stomp with USB to put its patches back." }
            if midi.pendingEditCount > 0 { return "Save or cancel the unsaved changes on the Stomp first." }
            if midi.isBackingUp { return "A backup is running. Wait for it to end." }
            if midi.namUploading { return "A NAM upload is running. Wait for it to end." }
            if midi.pendingSend != nil { return "Answer the open question about saving on the Stomp first." }
        }
        if wantsBanks {
            if !control.isConnected { return "Connect the Ampero Control to put its banks back." }
            if control.isBusy { return "The Ampero Control is busy. Wait for it to finish." }
            if control.pendingWrite != nil { return "Answer the open question about writing to the Control first." }
        }
        return nil
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 10) {
            if let reason = blockReason, !running {
                Text(reason)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !running {
                Text("Nothing is written before you press fuck, yeah.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 10)
            if !running {
                Button {
                    showConfirm = true
                } label: { Label("Restore…", systemImage: "arrow.counterclockwise.circle.fill") }
                    .buttonStyle(PillButtonStyle(color: Palette.teal, filled: true, compact: true))
                    .disabled(!canRestore)
                Button("Close") { dismiss() }
                    .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
            }
        }
    }

    // MARK: - Actions

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose a backup folder"
        panel.message = "Pick a backup folder that Ampero Desk made. It holds patches/ and ampero-control-banks.json."
        panel.prompt = "Choose backup"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        if let last = UserDefaults.standard.url(forKey: "restoreLastFolder"), FileManager.default.fileExists(atPath: last.path) {
            panel.directoryURL = last
        } else if FileManager.default.fileExists(atPath: AmperoBackup.baseFolder.path) {
            panel.directoryURL = AmperoBackup.baseFolder
        } else {
            panel.directoryURL = docs
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        UserDefaults.standard.set(url, forKey: "restoreLastFolder")
        loading = true
        contents = nil
        step = .idle
        startError = nil
        stompResult = ""
        bankResult = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = BackupContents.load(folder: url)
            DispatchQueue.main.async {
                contents = loaded
                loading = false
                restorePatches = !loaded.patches.isEmpty
                restoreBanks = !loaded.banks.isEmpty
            }
        }
    }

    /// Text of the "fuck, yeah / fuck, no" prompt: exactly what will be written.
    private var confirmText: String {
        guard let contents else { return "Nothing is written until you press fuck, yeah." }
        var lines: [String] = []
        if wantsPatches {
            let first = contents.patches.first?.label ?? ""
            let last = contents.patches.last?.label ?? ""
            lines.append("Stomp: write \(contents.patches.count) patch\(contents.patches.count == 1 ? "" : "es") (\(first) … \(last)) to the pedal. Each patch replaces the patch with the same number on the Stomp.")
        }
        if wantsBanks {
            lines.append("Ampero Control: write \(contents.banks.count) bank\(contents.banks.count == 1 ? "" : "s") (\(bankList(contents.banks))) to the pedal. Each bank replaces the bank with the same number on the Control. The bank write is experimental.")
        }
        lines.append("Nothing is written until you press fuck, yeah. fuck, yeah = restore it now · fuck, no = do not write.")
        return lines.joined(separator: "\n\n")
    }

    /// Called only from the "fuck, yeah" button.
    private func runRestore() {
        guard let contents else { return }
        startError = nil
        stompResult = ""
        bankResult = ""
        if wantsPatches {
            if midi.startStompRestore(patches: contents.patches.map { (index: $0.index, raw: $0.raw) }) {
                step = .stomp
                return
            }
            startError = midi.restoreMessage
            step = .done
            return
        }
        if wantsBanks {
            startBanks(contents)
        }
    }

    private func startBanks(_ contents: BackupContents) {
        if control.startBankRestore(contents.banks) {
            step = .control
        } else {
            bankResult = control.bankRestoreMessage
            step = .done
        }
    }
}
