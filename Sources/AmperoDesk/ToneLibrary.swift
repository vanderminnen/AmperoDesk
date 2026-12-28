import Foundation
import AppKit
import Combine

/// One tone file saved in the app library (a NAM model from Tone3000 or a file
/// the user added by hand).
struct ToneItem: Codable, Identifiable, Equatable {
    let id: UUID
    var fileName: String
    var title: String
    var creator: String
    var architecture: String
    var source: String          // "Tone3000" or "Imported"
    var sourceURL: String
    var addedAt: Date
    var byteCount: Int
}

/// The sounds saved in the app: files in
/// ~/Library/Application Support/AmperoDesk/tones plus tones.json (the list).
final class ToneLibrary: ObservableObject {
    @Published private(set) var tones: [ToneItem] = []
    /// Last thing that happened (for the status line on the Tone3000 page).
    @Published var status: String = ""

    let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("AmperoDesk", isDirectory: true)
            .appendingPathComponent("tones", isDirectory: true)
    }()

    private var listURL: URL { folder.deletingLastPathComponent().appendingPathComponent("tones.json") }

    init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: listURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let list = try? decoder.decode([ToneItem].self, from: data) {
            tones = list.filter { FileManager.default.fileExists(atPath: fileURL($0).path) }
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(tones) {
            try? FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: listURL, options: .atomic)
        }
    }

    func fileURL(_ item: ToneItem) -> URL { folder.appendingPathComponent(item.fileName) }

    func url(for item: ToneItem) -> URL { fileURL(item) }

    /// A file name in the library folder that does not exist yet.
    func freeURL(for name: String) -> URL {
        let clean = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let base = (clean as NSString).deletingPathExtension
        let ext = (clean as NSString).pathExtension
        var candidate = folder.appendingPathComponent(ext.isEmpty ? base : "\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }

    /// Add a tone file that is already in the library folder (for example a
    /// download from Tone3000). A ZIP with NAM files is unpacked, and each NAM
    /// file inside becomes a tone.
    @discardableResult
    func addFile(at url: URL, source: String, sourceURL: String = "") -> Int {
        let ext = url.pathExtension.lowercased()
        if ext == "zip" {
            let added = unpackZip(url, source: source, sourceURL: sourceURL)
            if added > 0 {
                try? FileManager.default.removeItem(at: url)
                status = added == 1 ? "Added 1 tone to My Library." : "Added \(added) tones to My Library."
                return added
            }
        }
        register(url, source: source, sourceURL: sourceURL)
        status = "Added \(url.lastPathComponent) to My Library."
        return 1
    }

    /// Ask for a tone file with the system file picker and add it to the library.
    @MainActor
    func importWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "Add a tone to My Library"
        panel.message = "Choose a Tone3000 NAM model (.nam) or a ZIP with NAM models."
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = []
        panel.allowedFileTypes = ["nam", "zip"]
        guard panel.runModal() == .OK else { return }
        var count = 0
        for url in panel.urls {
            let dest = freeURL(for: url.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: url, to: dest)
                count += addFile(at: dest, source: "Imported")
            } catch {
                status = "Could not add \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        if count > 0 { status = count == 1 ? "Added 1 tone to My Library." : "Added \(count) tones to My Library." }
    }

    private func unpackZip(_ zip: URL, source: String, sourceURL: String) -> Int {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("tone-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-o", "-q", zip.path, "-d", tmp.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return 0 }
        process.waitUntilExit()
        guard let enumerator = FileManager.default.enumerator(at: tmp, includingPropertiesForKeys: nil) else { return 0 }
        var count = 0
        for case let file as URL in enumerator where file.pathExtension.lowercased() == "nam" {
            let dest = freeURL(for: file.lastPathComponent)
            if (try? FileManager.default.copyItem(at: file, to: dest)) != nil {
                register(dest, source: source, sourceURL: sourceURL)
                count += 1
            }
        }
        return count
    }

    /// Put a file from the library folder into the list and read the NAM header.
    private func register(_ url: URL, source: String, sourceURL: String) {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        var title = (url.lastPathComponent as NSString).deletingPathExtension
        var creator = ""
        var architecture = ""
        if url.pathExtension.lowercased() == "nam",
           let data = try? Data(contentsOf: url, options: .mappedIfSafe),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let meta = object["metadata"] as? [String: Any] {
                if let n = meta["name"] as? String, !n.isEmpty { title = n }
                if let c = meta["author"] as? String, !c.isEmpty { creator = c }
            }
            if let version = object["version"] as? String, !version.isEmpty {
                architecture = "NAM \(version)"
            } else if object["architecture"] != nil {
                architecture = "NAM"
            }
        } else if url.pathExtension.lowercased() == "nam" {
            architecture = "NAM"
        }
        let item = ToneItem(id: UUID(), fileName: url.lastPathComponent, title: title, creator: creator,
                            architecture: architecture, source: source, sourceURL: sourceURL,
                            addedAt: Date(), byteCount: size)
        tones.removeAll { $0.fileName == item.fileName }
        tones.insert(item, at: 0)
        save()
    }

    /// Remove a tone from the list and delete its file.
    func remove(_ item: ToneItem) {
        try? FileManager.default.removeItem(at: fileURL(item))
        tones.removeAll { $0.id == item.id }
        save()
    }

    func reveal(_ item: ToneItem) {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL(item)])
    }
}
