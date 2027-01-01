import SwiftUI

@main
struct AmperoDeskApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var control = AmperoControlBLE()
    @StateObject private var stomp = StompMIDI()
    @StateObject private var bridge = BLEMidiBridge()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(control)
                .environmentObject(stomp)
                .environmentObject(bridge)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .defaultSize(width: 1260, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .help) {
                Button("Ampero Desk Help") {
                    NotificationCenter.default.post(name: .openAmperoHelp, object: nil)
                }
                .keyboardShortcut("?", modifiers: [.command])
                Divider()
                Button("Open User Manual (PDF)") {
                    UserManual.open()
                }
                Button("Save a Copy of the Manual…") {
                    UserManual.saveCopy()
                }
            }
        }
    }
}
