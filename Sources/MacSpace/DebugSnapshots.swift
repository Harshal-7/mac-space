#if DEBUG
    import AppKit
    import MacSpaceCore
    import SwiftUI

    /// Debug builds only. Saves pictures of the app's own window, using made-up data from `Fixtures`.
    /// It refuses to run on a real model, so it can never look at or change the real Mac.
    ///
    ///     MACSPACE_SNAPSHOTS=<folder> [MACSPACE_SNAP_SIZE=1080x720] .build/debug/MacSpace
    @MainActor
    enum DebugSnapshots {
        static func runIfAsked(_ model: AppModel) async {
            guard let folder = ProcessInfo.processInfo.environment["MACSPACE_SNAPSHOTS"] else { return }
            guard model.isFixture else {
                log("Refusing to take snapshots on a real model.")
                NSApp.terminate(nil)
                return
            }
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            let size = (ProcessInfo.processInfo.environment["MACSPACE_SNAP_SIZE"] ?? "1080x720").split(separator: "x")
                .compactMap { Double($0) }
            if size.count == 2 { mainWindow?.setContentSize(NSSize(width: size[0], height: size[1])) }
            let suffix = size.first.map { $0 < 1000 ? "-compact" : "" } ?? ""
            for appearance in [AppearanceChoice.light, .dark] {
                model.appearance = appearance
                await screens(model, folder, "\(appearance.rawValue)\(suffix)")
            }
            NSApp.terminate(nil)
        }

        private static func screens(_ model: AppModel, _ folder: String, _ look: String) async {
            for screen in Screen.allCases {
                model.screen = screen
                await snap(folder, "\(look)-\(screen.rawValue)")
            }
            // Selection, confirm sheet, notice
            model.screen = .recommendations
            model.selectRebuildable()
            await snap(folder, "\(look)-cleanup-selected")
            model.askToTrash(model.chosenItems)
            await snap(folder, "\(look)-confirm")
            model.showTrashConfirm = false
            model.pendingTrash = []
            model.selectedPaths = []
            model.screen = .overview
            model.showSetup = true
            await snap(folder, "\(look)-setup")
            model.showSetup = false
            model.notice = Notice("Moved 3 items (1.2 GB) to the Trash.", .success)
            await snap(folder, "\(look)-notice")
            model.notice = nil
            // Flows: onboarding, first scan, scanning, interrupted
            let saved = model.result
            model.result = nil
            model.screen = .overview
            model.onboardingDone = false
            await snap(folder, "\(look)-onboarding")
            model.onboardingDone = true
            await snap(folder, "\(look)-first-scan")
            model.scanning = true
            model.progressFiles = 128_431
            model.progressBytes = 41 * ByteFormat.gigabyte
            model.progressPath = "/Users/demo/Library/Application Support"
            await snap(folder, "\(look)-scanning")
            model.scanning = false
            model.scanProblem = .interrupted
            await snap(folder, "\(look)-interrupted")
            model.scanProblem = nil
            model.result = saved
        }

        static func log(_ text: String) {
            FileHandle.standardError.write((text + "\n").data(using: .utf8)!)
        }

        private static var mainWindow: NSWindow? {
            NSApp.windows.first { $0.isVisible && $0.identifier?.rawValue.hasPrefix("main") == true }
                ?? NSApp.windows.first { $0.isVisible }
        }

        /// The real on-screen pixels of our own window only.
        private static func capture(_ window: NSWindow) -> CGImage? {
            typealias Fn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
            guard let handle = dlopen(nil, RTLD_NOW), let sym = dlsym(handle, "CGWindowListCreateImage") else {
                return nil
            }
            let fn = unsafeBitCast(sym, to: Fn.self)
            return fn(.null, 8, UInt32(window.windowNumber), 1)?.takeRetainedValue()
        }

        private static func snap(_ folder: String, _ name: String, wait: Double = 1.2) async {
            try? await Task.sleep(for: .seconds(wait))
            NSApp.activate(ignoringOtherApps: true)
            mainWindow?.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(300))
            guard let target = mainWindow, let image = capture(target) else { return }
            write(image, "\(folder)/\(name).png")
            if let sheet = target.attachedSheet, let sheetImage = capture(sheet) {
                write(sheetImage, "\(folder)/\(name)-only.png")
            }
        }

        private static func write(_ image: CGImage, _ path: String) {
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(
                to: URL(fileURLWithPath: path))
        }
    }
#endif
