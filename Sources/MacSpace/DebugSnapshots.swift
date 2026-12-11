#if DEBUG
    import AppKit
    import MacSpaceCore

    /// Debug builds only. Saves real pictures of the app's own window, so layout bugs can be checked without
    /// Screen Recording access. Nothing on disk is touched; "trash" only pretends.
    ///
    ///     MACSPACE_SNAPSHOTS=<folder> [MACSPACE_SNAP_MODE=tour|trash|reopen|clicks] .build/debug/MacSpace
    @MainActor
    enum DebugSnapshots {
        static func runIfAsked(_ model: AppModel) async {
            guard let folder = ProcessInfo.processInfo.environment["MACSPACE_SNAPSHOTS"] else { return }
            for _ in 0..<120 where model.recommendations.isEmpty { try? await Task.sleep(for: .milliseconds(500)) }
            mainWindow?.setContentSize(NSSize(width: 1100, height: 720))
            switch ProcessInfo.processInfo.environment["MACSPACE_SNAP_MODE"] ?? "tour" {
            case "trash": await trash(model, folder)
            case "dark": await tour(model, folder, looks: [("dark", .darkAqua)])
            case "reopen": await reopen(folder)
            case "clicks": await clicks(model, folder)
            case "scroll": await scrolled(model, folder)
            default: await tour(model, folder)
            }
            NSApp.terminate(nil)
        }

        /// Every screen, sheet and the Settings window, in dark and light mode.
        private static func tour(
            _ model: AppModel, _ folder: String,
            looks: [(String, NSAppearance.Name)] = [("dark", .darkAqua), ("light", .aqua)]
        ) async {
            for (look, appearance) in looks {
                NSApp.appearance = NSAppearance(named: appearance)
                let only = ProcessInfo.processInfo.environment["MACSPACE_SNAP_ONLY"]
                for screen in Screen.allCases where only == nil || only == screen.rawValue {
                    model.screen = screen
                    await snap(folder, "\(look)-\(screen.rawValue)", wait: screen == .memory ? 3.5 : 1.5)
                }
                if only != nil { continue }
                model.screen = .recommendations
                model.askToTrash(Array(model.recommendations.flatMap(\.items).prefix(3)))
                await snap(folder, "\(look)-sheet-confirm")
                model.showTrashConfirm = false
                model.pendingTrash = []
                model.showSetup = true
                await snap(folder, "\(look)-sheet-setup")
                model.showSetup = false
                model.notice = Notice(
                    "Moved 3 items (1.2 GB) to the Trash. To free the space, empty the Trash in Finder.", .success)
                await snap(folder, "\(look)-notice")
                model.notice = nil
                // Same as choosing Mac Space → Settings… (⌘,).
                if let appMenu = NSApp.mainMenu?.items.first?.submenu,
                    let index = appMenu.items.firstIndex(where: { $0.keyEquivalent == "," })
                {
                    appMenu.performActionForItem(at: index)
                }
                try? await Task.sleep(for: .seconds(1))
                if let settings = NSApp.windows.first(where: {
                    $0.isVisible && $0 !== mainWindow && $0.frame.width > 200
                }) {
                    await snap(folder, "\(look)-settings", window: settings)
                    settings.close()
                }
            }
        }

        /// The Clean Up flow up to "Move to Trash", then the screen after a (pretend) cleanup.
        private static func trash(_ model: AppModel, _ folder: String) async {
            model.screen = .recommendations
            await snap(folder, "1-clean-up")
            let items = Array(model.recommendations.filter { $0.label == .safe }.flatMap(\.items).prefix(3))
            model.askToTrash(items)
            await snap(folder, "2-confirm")
            model.showTrashConfirm = false
            model.pendingTrash = []
            for item in items { model.result?.itemRemoved(path: item.path, size: item.size) }
            model.refreshRecommendations()
            model.notice = Notice(
                "Moved \(items.count) items to the Trash. To free the space, empty the Trash in Finder.", .success)
            await snap(folder, "3-after-trash")
        }

        /// Close the window, then do what a Dock click does, and check a window comes back.
        private static func reopen(_ folder: String) async {
            mainWindow?.performClose(nil)
            try? await Task.sleep(for: .seconds(1))
            log(
                "after close: \(visibleWindows) visible, all: \(NSApp.windows.map { "\($0.title)|\($0.identifier?.rawValue ?? "-")|\(type(of: $0))" })"
            )
            let target = NSAppleEventDescriptor(processIdentifier: ProcessInfo.processInfo.processIdentifier)
            let event = NSAppleEventDescriptor(
                eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication),
                targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                transactionID: AETransactionID(kAnyTransactionID))
            _ = try? event.sendEvent(options: [.noReply], timeout: 5)
            try? await Task.sleep(for: .seconds(2))
            log("after Dock click: \(visibleWindows) visible windows")
            await snap(folder, "reopened")
        }

        /// Clean Up scrolled to the bottom, to check content doesn't slide under the title.
        private static func scrolled(_ model: AppModel, _ folder: String) async {
            model.screen = .recommendations
            try? await Task.sleep(for: .seconds(1.5))
            let scrolls = allViews(mainWindow?.contentView).compactMap { $0 as? NSScrollView }
            if let page = scrolls.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) {
                let bottom = (page.documentView?.frame.height ?? 0) - page.contentView.bounds.height
                page.contentView.scroll(to: NSPoint(x: 0, y: max(0, bottom)))
                page.reflectScrolledClipView(page.contentView)
            }
            await snap(folder, "scrolled")
        }

        private static func allViews(_ view: NSView?) -> [NSView] {
            guard let view else { return [] }
            return [view] + view.subviews.flatMap { allViews($0) }
        }

        /// Real mouse clicks on the sidebar rows.
        private static func clicks(_ model: AppModel, _ folder: String) async {
            for (screen, y) in [
                (Screen.recommendations, 134.0), (.bigFiles, 170.0), (.history, 316.0), (.overview, 98.0),
            ] {
                await focus()
                click(x: 90, yFromTop: y)
                try? await Task.sleep(for: .milliseconds(600))
                log("clicked \(screen.title) → showing \(model.screen?.title ?? "nothing")")
            }
            await snap(folder, "after-clicks")
        }

        // MARK: Helpers

        static func log(_ text: String) {
            FileHandle.standardError.write((text + "\n").data(using: .utf8)!)
        }

        private static var visibleWindows: Int { NSApp.windows.filter { $0.isVisible && !$0.title.isEmpty }.count }

        private static var mainWindow: NSWindow? {
            NSApp.windows.first { $0.isVisible && !$0.title.isEmpty && !$0.title.contains("Settings") }
        }

        private static func focus() async {
            NSApp.activate(ignoringOtherApps: true)
            mainWindow?.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(300))
        }

        /// A real mouse click inside our own window, as if the user clicked there.
        private static func click(x: CGFloat, yFromTop: CGFloat) {
            guard let window = mainWindow else { return }
            let point = NSPoint(x: x, y: window.frame.height - yFromTop)
            func event(_ type: NSEvent.EventType) -> NSEvent? {
                NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            }
            // Queue the mouse-up first: a mouse-down starts a tracking loop that waits for it.
            if let up = event(.leftMouseUp) { NSApp.postEvent(up, atStart: false) }
            if let down = event(.leftMouseDown) { window.sendEvent(down) }
        }

        /// The real on-screen pixels of our own window (glass, toolbar and sheets included).
        private static func capture(_ window: NSWindow) -> CGImage? {
            typealias Fn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
            guard let handle = dlopen(nil, RTLD_NOW), let sym = dlsym(handle, "CGWindowListCreateImage") else {
                return nil
            }
            let fn = unsafeBitCast(sym, to: Fn.self)
            // .null rect, .optionIncludingWindow (8), .boundsIgnoreFraming (1)
            return fn(.null, 8, UInt32(window.windowNumber), 1)?.takeRetainedValue()
        }

        private static func snap(_ folder: String, _ name: String, wait: Double = 1.5, window: NSWindow? = nil)
            async
        {
            try? await Task.sleep(for: .seconds(wait))
            await focus()
            guard let target = window ?? mainWindow else { return }
            // A sheet is its own window on top of the main one.
            let sheet = target.attachedSheet
            guard let image = capture(target) else { return }
            write(image, "\(folder)/\(name).png")
            if let sheet, let sheetImage = capture(sheet) { write(sheetImage, "\(folder)/\(name)-only.png") }
        }

        private static func write(_ image: CGImage, _ path: String) {
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(
                to: URL(fileURLWithPath: path))
        }
    }
#endif
