import AppKit

/// The user manual PDF that ships inside the app bundle, and the actions
/// "Open the manual" and "Save a copy…" share between the Advanced page,
/// the help window and the Help menu.
enum UserManual {
    /// The manual inside the app bundle, or nil when the build has no PDF.
    static var url: URL? {
        Bundle.main.url(forResource: "UserManual", withExtension: "pdf")
    }

    /// Open the manual in the default PDF viewer (Preview). Returns false when the file is missing.
    @discardableResult
    static func open() -> Bool {
        guard let url else { return false }
        NSWorkspace.shared.open(url)
        return true
    }

    /// Ask where to save a copy and copy the PDF there.
    /// Returns nil when the user cancels the panel.
    static func saveCopy() -> Result<URL, Error>? {
        guard let source = url else {
            return .failure(NSError(domain: "AmperoDesk", code: 1, userInfo: [NSLocalizedDescriptionKey: "This build of the app has no manual file inside it. Build the app with Scripts/build-app.sh to include it."]))
        }
        let panel = NSSavePanel()
        panel.title = "Save the Ampero Desk user manual"
        panel.message = "Choose where to save the manual PDF."
        panel.prompt = "Save manual"
        panel.nameFieldStringValue = "Ampero Desk User Manual.pdf"
        panel.allowedFileTypes = ["pdf"]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let target = panel.url else { return nil }
        do {
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            try FileManager.default.copyItem(at: source, to: target)
            NSWorkspace.shared.activateFileViewerSelecting([target])
            return .success(target)
        } catch {
            return .failure(error)
        }
    }
}
