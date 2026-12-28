import SwiftUI

/// One switch of the Ampero Control after it is matched to the patch on the
/// Ampero II Stomp: an effect slot (CC 48...59), a scene (CC 25), Tap tempo
/// (CC 76), the Tuner (CC 60), Patch −/+ (CC 26/27) or the Looper (CC 62),
/// from Hotone's MIDI Control Information List.
struct MatchedFootswitch: Identifiable {
    let id: Int
    let slot: Int?
    let cc: Int
    let value: Int          // value for the first press (group A); group B always sends 0
    let label: String       // "A1" ... "B6", "SC2", "TAP", "TUNER", ...
    let name: String        // effect name
    let kind: PedalKind
    let color: Color
    let sendsToggle: Bool
    let isEffect: Bool
}

/// Something in the open Stomp patch that a Control switch can do. The user
/// picks up to four of them for FS 1...4 of the Control bank.
struct MatchOption: Identifiable {
    let id: String
    let label: String
    let name: String
    let kind: PedalKind
    let color: Color
    let liveOn: Bool?       // slot on/off in the current scene; nil for the others
    let slot: Int?
    let cc: Int
    let value: Int
    let sendsToggle: Bool
    let isEffect: Bool
    /// The Stomp footswitch (0...2) that already does this in the open patch,
    /// if any. A Stomp footswitch is not offered again to a Control switch.
    let stompFS: Int?
}

/// The four Ampero Control switches that fit the open Stomp patch.
struct StompPatchMatch {
    let patchNumber: Int?
    let patchName: String
    let scene: Int
    /// Everything the patch offers for a switch, in display order.
    let options: [MatchOption]
    /// The chosen option ids, in switch order (FS 1...4).
    let selectedIDs: [String]
    let switches: [MatchedFootswitch]

    var patchLabel: String {
        guard let n = patchNumber else { return "Patch" }
        return String(format: "P%02d-%d", n / 3, n % 3 + 1)
    }

    var patchTitle: String {
        patchName.isEmpty ? patchLabel : "\(patchLabel) “\(patchName)”"
    }

    /// The Control shows 16 characters for the bank name and the note.
    var bankName: String {
        String((patchName.isEmpty ? patchLabel : patchName).prefix(16))
    }

    var note: String {
        String("\(patchLabel) Stomp".prefix(16))
    }

    /// The Stomp footswitches (0...2) and what they do in the open patch.
    static func stompSwitches(from midi: StompMIDI) -> [PedalFootswitchInfo] {
        PedalTheme.footswitches(from: midi)
    }

    /// The Stomp footswitch (0...2) that already turns slot `slot` on and off
    /// in the open patch, if any.
    static func stompFootswitch(forSlot slot: Int, in midi: StompMIDI) -> Int? {
        for (fs, info) in stompSwitches(from: midi).enumerated() {
            switch info.action {
            case .slot(let s) where s == slot: return fs
            case .slots(let list) where list.contains(slot): return fs
            default: break
            }
        }
        return nil
    }

    /// The Stomp footswitch (0...2) that already does the option with id `id`
    /// in the open patch, if any. The 3 Stomp switches and the 4 Control
    /// switches make 7 switches, and no function goes to two of them.
    static func stompFootswitch(forOptionID id: String, in midi: StompMIDI) -> Int? {
        for (fs, info) in stompSwitches(from: midi).enumerated() {
            switch info.action {
            case .slot(let s) where id == "slot\(s)": return fs
            case .slots(let list) where list.contains(where: { id == "slot\($0)" }): return fs
            case .scene(let n) where id == "scene\(n)": return fs
            case .tap where id == "tap": return fs
            case .tuner where id == "tuner": return fs
            case .patchDown where id == "patchDown": return fs
            case .patchUp where id == "patchUp": return fs
            case .looper where id == "looper": return fs
            default: break
            }
        }
        return nil
    }

    /// Everything the open patch can give to a Control switch:
    /// the used effect slots (in signal order), Scene 1...3, Tap tempo,
    /// Tuner, Patch −, Patch + and the Looper. An option that a Stomp
    /// footswitch already does carries that switch in `stompFS`.
    static func candidates(from midi: StompMIDI) -> [MatchOption] {
        var list: [MatchOption] = []
        let used = (0..<12).filter { slot in
            midi.slotCodes.indices.contains(slot) && midi.slotCodes[slot] != nil
        }
        for slot in used {
            let code = midi.slotCodes[slot]
            let effect = code.flatMap { StompEffectLibrary.effect(code: $0) }
            let label = (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
            let name = midi.slotNames[slot] ?? effect?.name ?? "Effect"
            let module = effect?.module
            let on = midi.slotStates.indices.contains(slot) ? midi.slotStates[slot] : false
            list.append(MatchOption(id: "slot\(slot)", label: label, name: name,
                                    kind: PedalKind.of(module: module, group: effect?.group, name: name),
                                    color: PedalTheme.color(forModule: module), liveOn: on, slot: slot,
                                    cc: StompCC.slotBase + slot, value: 127, sendsToggle: true, isEffect: true,
                                    stompFS: stompFootswitch(forOptionID: "slot\(slot)", in: midi)))
        }
        for scene in 1...3 {
            list.append(MatchOption(id: "scene\(scene)", label: "SC\(scene)", name: "Scene \(scene)",
                                    kind: .scene, color: PedalTheme.white, liveOn: midi.currentScene == scene - 1,
                                    slot: nil, cc: StompCC.scene, value: scene, sendsToggle: false, isEffect: false,
                                    stompFS: stompFootswitch(forOptionID: "scene\(scene)", in: midi)))
        }
        list.append(MatchOption(id: "tap", label: "TAP", name: "Tap tempo", kind: .tapTempo,
                                color: PedalTheme.blue, liveOn: nil, slot: nil,
                                cc: StompCC.tapTempo, value: 127, sendsToggle: false, isEffect: false,
                                stompFS: stompFootswitch(forOptionID: "tap", in: midi)))
        list.append(MatchOption(id: "tuner", label: "TUNER", name: "Tuner", kind: .tuner,
                                color: PedalTheme.white, liveOn: midi.isTunerOn, slot: nil,
                                cc: StompCC.tuner, value: 127, sendsToggle: true, isEffect: false,
                                stompFS: stompFootswitch(forOptionID: "tuner", in: midi)))
        list.append(MatchOption(id: "patchDown", label: "PATCH −", name: "Previous patch", kind: .patch,
                                color: PedalTheme.white, liveOn: nil, slot: nil,
                                cc: StompCC.patchDown, value: 127, sendsToggle: false, isEffect: false,
                                stompFS: stompFootswitch(forOptionID: "patchDown", in: midi)))
        list.append(MatchOption(id: "patchUp", label: "PATCH +", name: "Next patch", kind: .patch,
                                color: PedalTheme.white, liveOn: nil, slot: nil,
                                cc: StompCC.patchUp, value: 127, sendsToggle: false, isEffect: false,
                                stompFS: stompFootswitch(forOptionID: "patchUp", in: midi)))
        list.append(MatchOption(id: "looper", label: "LOOPER", name: "Looper menu", kind: .loop,
                                color: PedalTheme.yellow, liveOn: nil, slot: nil,
                                cc: StompCC.looperMenu, value: 127, sendsToggle: true, isEffect: false,
                                stompFS: stompFootswitch(forOptionID: "looper", in: midi)))
        return list
    }

    /// The four switches the app picks when the user has not chosen any, from
    /// the options no Stomp footswitch does: the slots that are ON in the
    /// current scene first, then the other slots in signal order, then Tap
    /// tempo, Tuner and Scene 2.
    static func defaultSelection(from options: [MatchOption]) -> [String] {
        let free = options.filter { $0.stompFS == nil }
        var ids: [String] = []
        ids += free.filter { $0.isEffect && $0.liveOn == true }.map { $0.id }
        ids += free.filter { $0.isEffect && $0.liveOn != true }.map { $0.id }
        for id in ["tap", "tuner", "scene2"] where free.contains(where: { $0.id == id }) {
            ids.append(id)
        }
        ids += free.filter { !$0.isEffect }.map { $0.id }
        var unique: [String] = []
        for id in ids where !unique.contains(id) { unique.append(id) }
        return unique
    }

    /// Builds the match from the patch data the Stomp sent.
    /// `selection` holds the option ids the user picked, in switch order (FS 1
    /// first); nil = the app's own choice. A user's pick is used exactly as
    /// chosen: free switches are not filled from the defaults.
    static func current(from midi: StompMIDI, selection: [String]? = nil) -> StompPatchMatch? {
        guard midi.isOutputConnected else { return nil }
        let options = candidates(from: midi)
        guard !options.isEmpty else { return nil }
        let defaults = defaultSelection(from: options)
        var ids: [String] = []
        if let selection {
            for id in selection where options.contains(where: { $0.id == id && $0.stompFS == nil }) && !ids.contains(id) && ids.count < 4 {
                ids.append(id)
            }
        } else {
            for id in defaults where !ids.contains(id) && ids.count < 4 { ids.append(id) }
        }
        let switches: [MatchedFootswitch] = ids.enumerated().compactMap { index, id in
            guard let o = options.first(where: { $0.id == id }) else { return nil }
            return MatchedFootswitch(id: index, slot: o.slot, cc: o.cc, value: o.value, label: o.label,
                                     name: o.name, kind: o.kind, color: o.color,
                                     sendsToggle: o.sendsToggle, isEffect: o.isEffect)
        }
        return StompPatchMatch(patchNumber: midi.currentPresetNumber,
                               patchName: midi.currentPresetName,
                               scene: midi.currentScene,
                               options: options,
                               selectedIDs: ids,
                               switches: switches)
    }

    /// The four Control footswitches: each effect is a toggle (on / off),
    /// Tap tempo sends one message, the Tuner toggles, a scene sends its number.
    func footswitches(route: OutputRoute) -> [FootswitchConfig] {
        switches.map { sw in
            let on = ControlTemplate.action(sw.cc, sw.value, route: route)
            guard sw.sendsToggle else {
                return FootswitchConfig(mode: .single, groupA: [on], groupB: [])
            }
            let off = ControlTemplate.action(sw.cc, 0, route: route)
            return FootswitchConfig(mode: .toggle, groupA: [on], groupB: [off])
        }
    }
}
