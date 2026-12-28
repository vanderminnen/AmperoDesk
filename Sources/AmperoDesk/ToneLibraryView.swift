import SwiftUI
import AppKit

/// My Library: all the tones saved in the app (from Tone3000 or added by hand).
struct ToneLibraryView: View {
    @EnvironmentObject var library: ToneLibrary
    @EnvironmentObject var midi: StompMIDI
    @State private var pendingDelete: ToneItem?
    @State private var uploadItem: ToneItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if library.tones.isEmpty {
                    emptyCard
                } else {
                    listCard
                }
                aboutCard
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .confirmationDialog("Remove this tone from My Library?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { item in
            Button("Remove \(item.title)", role: .destructive) {
                library.remove(item)
                pendingDelete = nil
            }
            Button("Keep it", role: .cancel) { pendingDelete = nil }
        } message: { item in
            Text("The file \(item.fileName) is deleted from the app's library folder. This cannot be undone.")
        }
        .sheet(item: $uploadItem) { item in
            NamUploadSheet(item: item, folder: library.folder)
                .environmentObject(midi)
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("My Library")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text(library.tones.isEmpty
                     ? "Every tone you download from Tone3000, or add by hand, is kept here."
                     : "\(library.tones.count) tone\(library.tones.count == 1 ? "" : "s") saved in the app.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            Button { library.importWithPanel() } label: { Label("Add tone file…", systemImage: "plus.circle") }
                .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                .help("Add a NAM model (.nam) or a ZIP with NAM models to My Library.")
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([library.folder])
            } label: { Label("Show folder", systemImage: "folder") }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .help(library.folder.path)
        }
        .padding(.top, 28)
    }

    private var emptyCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "No tones yet", subtitle: "Nothing saved in the app", icon: "square.stack.3d.up")
                Text("Open Tone3000 from the left sidebar, log in, browse the library and download a tone. NAM models (.nam) and ZIP files with NAM models go straight into this library. You can also press Add tone file and pick a .nam file you downloaded before.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var listCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(library.tones) { item in
                    row(item)
                    if item.id != library.tones.last?.id {
                        Divider().overlay(Palette.stroke)
                    }
                }
            }
        }
    }

    private func row(_ item: ToneItem) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Palette.panelRaised)
                    .frame(width: 38, height: 38)
                Image(systemName: item.fileName.lowercased().hasSuffix(".nam") ? "waveform" : "doc.zipper")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(detail(item))
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if item.fileName.lowercased().hasSuffix(".nam") {
                Button { uploadItem = item } label: { Label("Send to Stomp…", systemImage: "arrow.up.circle.fill") }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .help("Convert this NAM model and store it in a NAM slot on the Ampero II Stomp.")
            }
            Button("Show in Finder") { library.reveal(item) }
                .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
            Button {
                pendingDelete = item
            } label: { Label("Remove", systemImage: "trash") }
                .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                .help("Delete this tone from My Library.")
        }
        .padding(.vertical, 4)
    }

    private func detail(_ item: ToneItem) -> String {
        var parts: [String] = []
        if !item.architecture.isEmpty { parts.append(item.architecture) }
        if !item.creator.isEmpty { parts.append("by \(item.creator)") }
        parts.append(item.source)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        parts.append("added \(formatter.string(from: item.addedAt))")
        parts.append(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))
        return parts.joined(separator: " · ")
    }

    private var aboutCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "Using a tone on the Stomp", subtitle: "Send a .nam file to a NAM slot", icon: "info.circle")
                Text("Press Send to Stomp… on a .nam tone. Pick a NAM slot (1 to 30) and confirm. The app converts the .nam file to the Stomp's .namb format and stores it in that slot on the pedal, the same way the Hotone editor does it. A model already in that slot is replaced. The Stomp does not play audio here: the app only sends the model. To hear it, right-click an FX slot in the FX chain on the Ampero II Stomp page and pick Put NAM slot here (or use NAM slots → Put in A1...B6), then save the patch if you want to keep it.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Library folder: \(library.folder.path)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.muted.opacity(0.9))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}


/// Sheet that sends one .nam file from My Library into a NAM slot on the
/// Ampero II Stomp (vendor command 0x08000000). The slot is stored on the
/// pedal, so the button asks once before sending.
struct NamUploadSheet: View {
    @EnvironmentObject var midi: StompMIDI
    @Environment(\.dismiss) private var dismiss
    let item: ToneItem
    let folder: URL

    @State private var slot = 0
    @State private var name = ""
    @State private var sent = false
    @State private var prepared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Send to the Ampero II Stomp")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text(item.fileName)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                StatusDot(color: midi.isOutputConnected ? Palette.green : Palette.muted.opacity(0.4))
                Text(midi.isOutputConnected
                     ? "Stomp output connected."
                     : "No Stomp MIDI output. Pick one on the Ampero II Stomp page first.")
                    .font(.system(size: 11))
                    .foregroundStyle(midi.isOutputConnected ? Palette.text : Palette.red)
            }

            if !sent {
                HStack(spacing: 10) {
                    Text("NAM slot")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    Picker("NAM slot", selection: $slot) {
                        ForEach(0..<30, id: \.self) { i in
                            Text(slotLabel(i)).tag(i)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 300)
                    .disabled(midi.namUploading)
                    Button("Read slot list") { midi.requestNamList() }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(!midi.isOutputConnected || midi.namUploading)
                        .help("Ask the Stomp which name each NAM slot holds now.")
                }
                HStack(spacing: 10) {
                    Text("Name on the Stomp")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.text)
                    TextField("Up to 16 characters", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: 300)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.panel))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                        .onChange(of: name) { newValue in
                            if newValue.count > 16 { name = String(newValue.prefix(16)) }
                        }
                        .disabled(midi.namUploading)
                }
                if !midi.isOutputConnected || midi.namListKnown == false {
                    Text("The NAM slots can be empty, or they can hold a model from before. The Stomp confirms each upload, so the app reports if it did not arrive.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("This stores the model in NAM Slot \(slot + 1) on the pedal. If another model sits in that slot, the Stomp replaces it with this one. The Stomp does not play it yet: after the upload, put NAM Slot \(slot + 1) into an FX slot (right-click the slot in the FX chain on the Ampero II Stomp page, or use NAM slots → Put in A1...B6), then save the patch if you want to keep it.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.text.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !midi.namStatus.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    if midi.namUploading { ProgressView().controlSize(.small) }
                    Text(midi.namStatus)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(sent && !midi.namUploading && midi.namStatus.hasPrefix("Done") ? Palette.green : Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.panel))
            }

            HStack(spacing: 10) {
                Spacer()
                if sent {
                    Button("Close") { dismiss() }
                        .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                } else {
                    Button("fuck, no") { dismiss() }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                        .disabled(midi.namUploading)
                    Button("fuck, yeah, send it") {
                        midi.uploadNam(fileURL: folder.appendingPathComponent(item.fileName), slot: slot, displayName: name)
                        sent = true
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .disabled(!midi.isOutputConnected || midi.namUploading || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .padding(22)
        .frame(width: 620, alignment: .leading)
        .background(Palette.background)
        .onAppear {
            guard !prepared else { return }
            prepared = true
            let base = (item.fileName as NSString).deletingPathExtension
            name = String(base.prefix(16))
            midi.namStatus = ""
            midi.requestNamList()
        }
    }

    private func slotLabel(_ i: Int) -> String {
        let current = i < midi.namSlots.count ? midi.namSlots[i] : ""
        return "NAM Slot \(i + 1)" + (current.isEmpty ? "" : " · \(current)")
    }
}
