import AppKit

/// App delegate: warns before the app quits while the Ampero II Stomp has
/// unsaved preview edits. The edits stay in the pedal's edit buffer, and the
/// undo list is kept for the next start. Nothing is saved to the patch.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The app's Stomp object. RootView hands it over when the window appears.
    weak var midi: StompMIDI?
    /// True after the user answered "fuck, yeah, quit" once.
    private var quitConfirmed = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let midi, midi.pendingEditCount > 0, !quitConfirmed else { return .terminateNow }
        let count = midi.pendingEditCount
        let patch = midi.currentPresetName.isEmpty ? "the current patch" : "\"\(midi.currentPresetName)\""
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Quit with \(count) unsaved preview change\(count == 1 ? "" : "s") on the Stomp?"
        alert.informativeText = "The changes on \(patch) are not stored in the patch. They stay in the Stomp's edit buffer, and the undo list is kept for the next start. Press Push to Ampero II Stomp first if you want to store them in the patch.\n\nfuck, yeah, quit = close the app now · fuck, no = go back to the app"
        alert.addButton(withTitle: "fuck, no")
        alert.addButton(withTitle: "fuck, yeah, quit")
        let answer = alert.runModal()
        if answer == .alertSecondButtonReturn {
            quitConfirmed = true
            return .terminateNow
        }
        return .terminateCancel
    }
}
