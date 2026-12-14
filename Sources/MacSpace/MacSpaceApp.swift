import AppKit
import SwiftUI

@main
struct MacSpaceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel

    init() {
        // Lets the app show in the Dock and take focus even when started from the terminal.
        NSApplication.shared.setActivationPolicy(.regular)
        #if DEBUG
            // Pictures and tests run on made-up data, never on this Mac's real files.
            if ProcessInfo.processInfo.environment["MACSPACE_FIXTURES"] != nil
                || ProcessInfo.processInfo.environment["MACSPACE_SNAPSHOTS"] != nil
            {
                _model = State(initialValue: Fixtures.model())
                return
            }
        #endif
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        Window("Mac Space", id: "main") {
            ContentView()
                .themed(model)
                .frame(minWidth: Theme.Size.minWindow.width, minHeight: Theme.Size.minWindow.height)
                .background(WindowSetup())
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshAccess()
                    model.refreshRunning()
                }
                #if DEBUG
                    .task { await DebugSnapshots.runIfAsked(model) }
                #endif
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: Theme.Size.launchWindow.width, height: Theme.Size.launchWindow.height)
        .commands {
            CommandGroup(replacing: .newItem) {}
            // Settings is a page inside the window now, so ⌘, switches to it.
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.screen = .settings }.keyboardShortcut(",")
            }
            CommandMenu("Scan") {
                Button("Scan Again") { model.scan() }
                    .keyboardShortcut("r")
                    .disabled(model.scanning)
                Button("Stop Scan") { model.cancelScan() }
                    .keyboardShortcut(".")
                    .disabled(!model.scanning)
            }
        }
    }
}

/// Keeps Mac Space running when its window is closed (a scan can carry on), so a Dock click brings it back.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Dock click with no window open: bring the main window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows,
            let window = sender.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true })
        {
            window.makeKeyAndOrderFront(nil)
            return false
        }
        return true
    }
}

/// Makes the window's own title bar see-through, so the toolbar and sidebar draw up to the top edge.
private struct WindowSetup: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = false
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

extension View {
    /// Applies the colour theme and light/dark choice from Settings.
    func themed(_ model: AppModel) -> some View {
        environment(model)
            .tint(model.accent.accent)
            .environment(\.appAccent, model.accent.accent)
            .environment(\.fixtureMode, model.isFixture)
            .preferredColorScheme(model.appearance.scheme)
    }
}
