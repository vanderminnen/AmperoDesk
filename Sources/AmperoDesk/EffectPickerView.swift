import SwiftUI

/// Sheet: pick another pedal for one FX chain slot.
/// - First it lists all pedals of the same family (module) as the one in the
///   slot: a distortion pedal shows all drive and distortion pedals.
/// - At the bottom of that list there is a button to show every pedal, sorted
///   by FX category, with a short description of each pedal.
/// Choosing a pedal sends the Hotone "set algorithm" command to the Stomp.
/// That changes the sound at once (preview); nothing is saved until Save patch.
struct EffectPickerView: View {
    @EnvironmentObject var midi: StompMIDI
    @Environment(\.dismiss) private var dismiss
    let slot: Int
    @State private var query = ""
    @State private var showAll = false

    private var slotLabel: String {
        (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
    }

    private var current: StompEffect? {
        guard midi.slotCodes.indices.contains(slot), let code = midi.slotCodes[slot] else { return nil }
        return StompEffectLibrary.effect(code: code)
    }

    private var module: String { current?.module ?? "" }

    private var family: [StompEffect] {
        StompEffectLibrary.family(ofModule: module)
    }

    /// Families that the app can switch to (a known category byte exists).
    private var allByCategory: [(module: String, effects: [StompEffect])] {
        StompEffectLibrary.pickerModules.compactMap { m in
            let list = StompEffectLibrary.family(ofModule: m)
            return list.isEmpty ? nil : (m, list)
        }
    }

    private var allCount: Int { allByCategory.reduce(0) { $0 + $1.effects.count } }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespaces).lowercased()
    }

    private func matches(_ effect: StompEffect) -> Bool {
        let q = trimmedQuery
        guard !q.isEmpty else { return true }
        return effect.name.lowercased().contains(q)
            || effect.group.lowercased().contains(q)
            || effect.history.lowercased().contains(q)
            || StompEffectLibrary.familyTitle(effect.module).lowercased().contains(q)
    }

    private var canSwitch: Bool {
        current != nil && StompEffectLibrary.category(forModule: module) != nil
    }

    /// Rows that put a pedal into the slot: a populated slot of a family the
    /// app can switch, or an empty slot (every pedal in the list has a category).
    private var rowsSwitchable: Bool { canSwitch || current == nil }

    private var shown: [StompEffect] {
        family.filter(matches)
    }

    /// Groups in the order of the sorted list (for example Boost, Compressor).
    private var groups: [(name: String, effects: [StompEffect])] {
        var order: [String] = []
        var map: [String: [StompEffect]] = [:]
        for effect in shown {
            let key = effect.group.isEmpty ? "Other" : effect.group
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(effect)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private var allSections: [(module: String, effects: [StompEffect])] {
        allByCategory.compactMap { section in
            let list = section.effects.filter(matches)
            return list.isEmpty ? nil : (section.module, list)
        }
    }

    private var allShownCount: Int {
        allSections.reduce(0) { $0 + $1.effects.count }
    }

    private var showingAll: Bool { showAll || !canSwitch }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Palette.stroke)
            filterBar
            Divider().overlay(Palette.stroke)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if showingAll {
                        allList
                    } else {
                        familyList
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 620, height: 700)
        .background(Palette.background)
        .onChange(of: slot) { _ in showAll = false; query = "" }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headerTitle)
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Palette.text)
                Text(headerText)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Close") { dismiss() }
                .buttonStyle(PillButtonStyle(color: Palette.muted, filled: false, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(16)
    }

    private var headerTitle: String {
        if current == nil { return "PICK A PEDAL FOR SLOT \(slotLabel)" }
        if showingAll {
            return "ALL FX PEDALS · SORTED BY CATEGORY"
        }
        return "PICK A NEW \(StompEffectLibrary.familyTitle(module).uppercased()) PEDAL"
    }

    private var headerText: String {
        guard let current else {
            let count = trimmedQuery.isEmpty ? allCount : allShownCount
            return "Slot \(slotLabel) is empty. The list shows all \(count) pedals the app can put here, sorted by FX category, with a short description of each. Pick one and the sound changes at once. It is a preview: press Save patch to store it."
        }
        if showingAll {
            let count = trimmedQuery.isEmpty ? allCount : allShownCount
            return "Slot \(slotLabel) has \(current.name). The list shows \(count) of \(allCount) pedals, sorted by FX category, with a short description of each. Pick one and the sound changes at once. It is a preview: press Save patch to store it."
        }
        if !canSwitch {
            return "Slot \(slotLabel) has \(current.name). The app cannot switch \(StompEffectLibrary.familyTitle(module)) pedals yet, so the full list below is read-only for this slot."
        }
        return "Slot \(slotLabel) has \(current.name). The list shows all \(family.count) \(StompEffectLibrary.familyTitle(module).lowercased()) pedals. Pick one and the sound changes at once. It is a preview: press Save patch to store it."
    }

    // MARK: - Same-family list

    @ViewBuilder
    private var familyList: some View {
        if shown.isEmpty {
            Text("No \(StompEffectLibrary.familyTitle(module).lowercased()) pedal matches “\(query)”.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .padding(.vertical, 12)
        }
        ForEach(groups, id: \.name) { group in
            Text(group.name.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Palette.muted)
                .padding(.top, 8)
            ForEach(group.effects, id: \.code) { effect in
                row(effect, detail: effect.history, lineLimit: 1)
            }
        }
        Button {
            showAll = true
            query = ""
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Show all FX pedals")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.text)
                    Text("All \(allCount) pedals from every category the app can switch to, sorted by FX category.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.accentSoft.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.accent.opacity(0.55), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help("Show every FX pedal, sorted by FX category, with a description of each.")
        .padding(.top, 12)
    }

    // MARK: - All pedals list

    @ViewBuilder
    private var allList: some View {
        if canSwitch {
            Button {
                showAll = false
                query = ""
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 10, weight: .bold))
                    Text("Back to \(StompEffectLibrary.familyTitle(module)) pedals only")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Palette.accent)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .help("Show only the pedals of the same family as the one in slot \(slotLabel).")
        }
        if allSections.isEmpty {
            Text("No pedal matches “\(query)”.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .padding(.vertical, 12)
        }
        ForEach(allSections, id: \.module) { section in
            Text("\(StompEffectLibrary.familyTitle(section.module).uppercased()) · \(section.effects.count)")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Palette.accent.opacity(0.9))
                .padding(.top, 10)
            ForEach(section.effects, id: \.code) { effect in
                row(effect, detail: description(of: effect), lineLimit: 2, switchable: rowsSwitchable)
            }
        }
    }

    private func description(of effect: StompEffect) -> String {
        let history = effect.history.trimmingCharacters(in: .whitespacesAndNewlines)
        if !history.isEmpty { return history }
        let group = effect.group.isEmpty ? effect.module : effect.group
        return "\(group) pedal from the Hotone Ampero II effect list. The list gives no description for this model."
    }

    // MARK: - Row

    private func row(_ effect: StompEffect, detail: String, lineLimit: Int, switchable: Bool = true) -> some View {
        let isCurrent = current?.code == effect.code
        let color = StompEffectTheme.baseColor(for: effect)
        let kind = PedalKind.of(module: effect.module, group: effect.group, name: effect.name)
        return Button {
            guard switchable, midi.replaceSlotEffect(slot: slot, with: effect) else { return }
            dismiss()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                PedalTypeIcon(kind: kind, color: color, size: 26)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(effect.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text(effect.group.isEmpty ? effect.module : effect.group)
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                    }
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted.opacity(0.95))
                            .lineLimit(lineLimit)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                if isCurrent {
                    Text("CURRENT")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Palette.accentSoft))
                        .overlay(Capsule().stroke(Palette.accent.opacity(0.6), lineWidth: 1))
                } else if switchable {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isCurrent ? Palette.accentSoft.opacity(0.5) : Palette.panel))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(isCurrent ? Palette.accent.opacity(0.6) : Palette.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!switchable)
        .help(isCurrent
              ? "\(effect.name) is in slot \(slotLabel) now."
              : (switchable ? "Put \(effect.name) in slot \(slotLabel) (preview)." : "The app cannot switch \(StompEffectLibrary.familyTitle(effect.module)) pedals yet."))
    }

    // MARK: - Search filter (top of the sheet)

    private var filterBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
            TextField("Search pedals by name, group or text", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain)
                .help("Clear the search")
            }
            Text(countText)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.muted)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.panel))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var countText: String {
        if showingAll {
            return "\(allShownCount) of \(allCount) pedals"
        }
        return "\(shown.count) of \(family.count) pedals"
    }
}
