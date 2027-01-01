import Foundation
import AppKit

/// Writes the "Save all patches and settings" backup from the Advanced page.
/// A backup is a folder with a date in its name, in the folder the user chose
/// (the default is ~/Documents/Ampero Desk Backups):
/// - `patches/P00-1.raw` … the patch data of every Ampero II Stomp patch (300 files)
/// - `ampero-control-banks.json`  all Ampero Control banks saved in the app
/// - `app-settings.json`          the app's own saved settings
/// - `stomp-current-patch.json`   the patch that was loaded when the backup started
/// - `manifest.json`              what is in the folder, counts, and what was skipped
enum AmperoBackup {
    static var baseFolder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return docs.appendingPathComponent("Ampero Desk Backups", isDirectory: true)
    }

    static var controlStoreURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("AmperoDesk", isDirectory: true)
            .appendingPathComponent("control-banks.json")
    }

    /// Make a new folder with the date and time in its name, inside `parent`
    /// (the folder the user chose). Without `parent` it goes in baseFolder.
    static func newFolder(in parent: URL? = nil) -> URL {
        let base = parent ?? baseFolder
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let folder = base.appendingPathComponent("Backup \(formatter.string(from: Date()))", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Copy the Ampero Control banks the app holds. Returns how many banks were copied, or nil when the app holds none yet.
    @discardableResult
    static func writeControlBanks(to folder: URL) -> Int? {
        let src = controlStoreURL
        guard let data = try? Data(contentsOf: src) else { return nil }
        try? data.write(to: folder.appendingPathComponent("ampero-control-banks.json"), options: .atomic)
        return countBanks(in: data)
    }

    private static func countBanks(in data: Data) -> Int? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (object["banks"] as? [Any])?.count
    }

    /// Save the app's own settings (UserDefaults of the app): the map bank picker,
    /// the shown/hidden cards, and any other key the app stored.
    static func writeSettings(to folder: URL) {
        var out: [String: String] = [:]
        if let domain = Bundle.main.bundleIdentifier, let values = UserDefaults.standard.persistentDomain(forName: domain) {
            for (key, value) in values { out[key] = "\(value)" }
        }
        for key in ["linkMapBank", "stompShowControlCard"] where out[key] == nil {
            if let value = UserDefaults.standard.object(forKey: key) { out[key] = "\(value)" }
        }
        let payload: [String: Any] = [
            "savedAt": ISO8601DateFormatter().string(from: Date()),
            "note": "Settings the app stores for itself. Copy into the app by hand if you need them again.",
            "settings": out,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: folder.appendingPathComponent("app-settings.json"), options: .atomic)
        }
    }

    /// Write the Stomp patch that is loaded right now (the data the app holds:
    /// patch name and number, each FX slot, scene values, footswitch functions).
    static func writeCurrentStompPatch(to folder: URL, midi: StompMIDI) {
        guard let number = midi.currentPresetNumber else { return }
        let patchText = String(format: "P%02d-%d", number / 3, number % 3 + 1)
        var slots: [[String: Any]] = []
        for slot in 0..<12 {
            guard midi.slotCodes.indices.contains(slot), let code = midi.slotCodes[slot] else { continue }
            let position = (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
            let effect = StompEffectLibrary.effect(code: code)
            let base = slot * 25
            var values: [Double] = []
            for param in 0..<25 {
                let index = base + param
                values.append(midi.effectValues.indices.contains(index) ? midi.effectValues[index] : 0)
            }
            slots.append([
                "position": position,
                "effect": midi.slotNames.indices.contains(slot) ? (midi.slotNames[slot] ?? "") : "",
                "code": String(format: "0x%08X", code),
                "module": effect?.module ?? "",
                "category": midi.slotCategories.indices.contains(slot) ? (midi.slotCategories[slot].map { Int($0) } ?? -1) : -1,
                "on": midi.slotStates.indices.contains(slot) ? midi.slotStates[slot] : false,
                "values": values,
            ])
        }
        let payload: [String: Any] = [
            "savedAt": ISO8601DateFormatter().string(from: Date()),
            "patchNumber": patchText,
            "patchIndexZeroBased": number,
            "name": midi.currentPresetName,
            "scene": midi.currentScene + 1,
            "note": "The Stomp patch that was loaded when the backup started. Its stored data is in patches/\(patchText).raw.",
            "slots": slots,
            "footswitchClick": midi.footswitchClick.map { Int($0) },
            "ctrlTargets": midi.ctrlTargets.map { $0.map { $0 ? 1 : 0 } },
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: folder.appendingPathComponent("stomp-current-patch.json"), options: .atomic)
        }
    }

    /// Write manifest.json: what the folder holds and what was skipped.
    static func writeManifest(folder: URL, stompSaved: Int, stompTotal: Int, stompMissing: [Int],
                              stompStopped: Bool, controlBanks: Int?, stompNote: String) {
        var files: [String] = []
        if let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in enumerator where url.lastPathComponent != "manifest.json" {
                let rel = url.path.replacingOccurrences(of: folder.path + "/", with: "")
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                files.append("\(rel) (\(size) bytes)")
            }
        }
        let missingText = stompMissing.map { String(format: "P%02d-%d", $0 / 3, $0 % 3 + 1) }
        let info: [String: Any] = [
            "app": "Ampero Desk \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")",
            "savedAt": ISO8601DateFormatter().string(from: Date()),
            "folder": folder.path,
            "stompPatches": [
                "saved": stompSaved,
                "total": stompTotal,
                "stoppedEarly": stompStopped,
                "missing": missingText,
                "note": stompNote,
            ],
            "amperoControlBanksSaved": controlBanks.map { $0 as Any } ?? NSNull(),
            "files": files.sorted(),
            "howToUse": "patches/*.raw are the patch data the Stomp sent over USB MIDI for each stored patch. To put them back, open Ampero Desk, go to Advanced, press Restore from backup…, pick this folder and confirm with fuck, yeah. ampero-control-banks.json is the file the app itself stores in ~/Library/Application Support/AmperoDesk/.",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: folder.appendingPathComponent("manifest.json"), options: .atomic)
        }
    }
}
