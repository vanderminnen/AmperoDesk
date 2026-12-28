import SwiftUI

/// Sheet: the 30 NAM slots on the Ampero II Stomp. From here a slot goes into
/// an FX slot of the current patch (preview, edit buffer only), or gets a new
/// name or is deleted. Rename and delete change the pedal, so each waits for
/// the "fuck, yeah" / "fuck, no" buttons in the row.
struct NamSlotsSheet: View {
    @EnvironmentObject var midi: StompMIDI
    @Environment(\.dismiss) private var dismiss

    /// FX slot (0...11) that "Put in …" fills.
    @State private var target = 0
    /// Slot whose name is being typed, and the typed text.
    @State private var editing: Int?
    @State private var draft = ""
    /// Slot that waits for "fuck, yeah, delete it" / "fuck, no".
    @State private var deleteSlot: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            targetRow
            Divider().overlay(Palette.stroke)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(0..<30, id: \.self) { slot in
                        row(slot)
                    }
                }
                .padding(.vertical, 2)
            }
            if !midi.namStatus.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    if midi.namUploading { ProgressView().controlSize(.small) }
                    Text(midi.namStatus)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(midi.namStatus.hasPrefix("Done") && !midi.namUploading ? Palette.green : Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.panel))
            }
            HStack {
                Text("Put in FX slot changes the edit buffer only, like picking a pedal. Press Save patch on the Ampero II Stomp page to keep it. Rename and delete change the stored slot on the pedal.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button("Close") { dismiss() }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
            }
        }
        .padding(22)
        .frame(width: 760, height: 660, alignment: .leading)
        .background(Palette.background)
        .onAppear {
            midi.namStatus = ""
            midi.requestNamList()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("NAM slots on the Stomp")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("30 slots for NAM models. A patch uses one through an FX slot set to NAM Slot 1...30.")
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
            Button("Read slot list") { midi.requestNamList() }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .disabled(!midi.isOutputConnected || midi.namUploading)
                .help("Ask the Stomp which name each NAM slot holds now.")
        }
    }

    private var targetRow: some View {
        HStack(spacing: 10) {
            Text("FX slot to fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.text)
            Picker("FX slot", selection: $target) {
                ForEach(0..<12, id: \.self) { i in
                    Text(fxSlotLabel(i)).tag(i)
                }
            }
            .labelsHidden()
            .frame(width: 220)
            Text("Current patch: \(midi.currentPresetName.isEmpty ? "name not read" : midi.currentPresetName)")
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func row(_ slot: Int) -> some View {
        let empty = !(slot < midi.namSlots.count) || midi.namSlots[slot].isEmpty
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("NAM Slot \(slot + 1)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 78, alignment: .leading)
                Text(empty ? (midi.namListKnown ? "empty" : "not read yet") : midi.namSlots[slot])
                    .font(.system(size: 12, weight: empty ? .regular : .semibold))
                    .foregroundStyle(empty ? Palette.muted.opacity(0.7) : Palette.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if editing == slot {
                    TextField("Up to 16 characters", text: $draft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(width: 190)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.panel))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
                        .onChange(of: draft) { newValue in
                            if newValue.count > 16 { draft = String(newValue.prefix(16)) }
                        }
                    Button("fuck, no") { editing = nil }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button("fuck, yeah, rename") {
                        midi.renameNam(slot: slot, to: draft)
                        editing = nil
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || midi.namUploading)
                } else if deleteSlot == slot {
                    Text("Delete this model from the Stomp?")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.red)
                    Button("fuck, no") { deleteSlot = nil }
                        .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                    Button("fuck, yeah, delete it") {
                        midi.deleteNam(slot: slot)
                        deleteSlot = nil
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.red, filled: true, compact: true))
                    .disabled(midi.namUploading)
                } else {
                    Button {
                        _ = midi.replaceSlotWithNam(slot: target, namSlot: slot)
                    } label: {
                        Label("Put in \(fxSlotLabel(target))", systemImage: "arrow.right.circle")
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.accent, filled: true, compact: true))
                    .disabled(!midi.isOutputConnected || midi.namUploading)
                    .help("Set \(fxSlotLabel(target)) of the current patch to NAM Slot \(slot + 1). This is a preview: press Save patch to keep it.")
                    Button("Rename…") {
                        draft = slot < midi.namSlots.count ? midi.namSlots[slot] : ""
                        editing = slot
                        deleteSlot = nil
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.teal, filled: false, compact: true))
                    .disabled(empty || !midi.isOutputConnected || midi.namUploading)
                    Button("Delete…") {
                        deleteSlot = slot
                        editing = nil
                    }
                    .buttonStyle(PillButtonStyle(color: Palette.red, filled: false, compact: true))
                    .disabled(empty || !midi.isOutputConnected || midi.namUploading)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(editing == slot || deleteSlot == slot ? Palette.panelRaised : Color.clear)
        )
    }

    private func fxSlotLabel(_ i: Int) -> String {
        (i < 6 ? "A" : "B") + "\(i % 6 + 1)"
    }
}
