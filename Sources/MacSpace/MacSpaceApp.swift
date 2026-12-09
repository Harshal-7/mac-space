import AppKit
import SwiftUI

@main
struct MacSpaceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    init() {
        // Lets the app show in the Dock and take focus even when started from the terminal.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        Window("Mac Space", id: "main") {
            ContentView()
                .themed(model)
                .frame(minWidth: 920, minHeight: 620)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshAccess()
                    model.refreshRunning()
                }
                #if DEBUG
                    .task { await DebugSnapshots.runIfAsked(model) }
                #endif
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Scan") {
                Button("Scan Again") { model.scan() }
                    .keyboardShortcut("r")
                    .disabled(model.scanning)
            }
        }

        Settings {
            SettingsView().themed(model)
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
            // The rebuilt window forgets the sidebar width, so set it again once it's laid out.
            DispatchQueue.main.async { Self.splitView(in: window.contentView)?.setPosition(240, ofDividerAt: 0) }
            return false
        }
        return true
    }

    private static func splitView(in view: NSView?) -> NSSplitView? {
        guard let view else { return nil }
        if let split = view as? NSSplitView { return split }
        return view.subviews.lazy.compactMap { splitView(in: $0) }.first
    }
}

extension View {
    /// Applies the colour theme picked in Settings.
    func themed(_ model: AppModel) -> some View {
        environment(model)
            .tint(model.accent.accent)
            .environment(\.appAccent, model.accent.accent)
            .environment(\.ringPalette, model.accent.ring)
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Theme.Space.m)], spacing: Theme.Space.m)
                {
                    ForEach(AccentTheme.allCases) { theme in
                        Button {
                            model.accent = theme
                        } label: {
                            HStack(spacing: Theme.Space.s) {
                                Circle().fill(theme.accent).frame(width: 18, height: 18)
                                    .overlay {
                                        if model.accent == theme {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .heavy))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                Text(theme.name)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: Theme.Radius.control)
                                    .strokeBorder(model.accent == theme ? theme.accent : Theme.cardEdge, lineWidth: 1.5)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: {
                Text("Color")
            } footer: {
                Text("Used for buttons, ticks and the folder chart. Light and dark mode follow your Mac's setting.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("What Mac Space scans") {
                Text(
                    "Your home folder and the Applications folder. It reads only sizes and dates, never what's inside your files, and it never touches macOS system files."
                )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
