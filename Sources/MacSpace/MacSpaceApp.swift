import AppKit
import SwiftUI

@main
struct MacSpaceApp: App {
    @State private var model = AppModel()

    init() {
        // Lets the app show in the Dock and take focus even when started from the terminal.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Mac Space") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .tint(.teal)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshAccess()
                }
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Scan") {
                Button("Scan Now") { model.scan() }
                    .keyboardShortcut("r")
                    .disabled(model.scanning)
            }
        }
    }
}
