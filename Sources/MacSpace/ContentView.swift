import AppKit
import MacSpaceCore
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case overview, recommendations, bigFiles, memory, history, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .recommendations: return "Clean Up"
        case .bigFiles: return "Big Files"
        case .memory: return "Memory"
        case .history: return "History"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "chart.pie.fill"
        case .recommendations: return "sparkles"
        case .bigFiles: return "doc.on.doc.fill"
        case .memory: return "memorychip.fill"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape.fill"
        }
    }

    /// Screens that work without a finished scan.
    var worksWithoutScan: Bool {
        switch self {
        case .memory, .history, .settings: return true
        case .overview, .recommendations, .bigFiles: return false
        }
    }

    /// The ⌘ number that opens the screen.
    var shortcutKey: KeyEquivalent {
        KeyEquivalent(Character("\((Screen.allCases.firstIndex(of: self) ?? 0) + 1)"))
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    @State private var showSidebar = true

    var body: some View {
        @Bindable var model = model
        let screen = model.screen ?? .overview
        ZStack {
            HStack(spacing: 0) {
                if showSidebar {
                    SidebarView(badge: badge(for:))
                        .frame(width: Theme.Size.sidebarWidth)
                        .background(Theme.sidebar)
                    Rectangle().fill(Theme.line).frame(width: 1)
                }
                VStack(spacing: 0) {
                    ToolbarBar(screen: screen, showSidebar: $showSidebar)
                    Rectangle().fill(Theme.line).frame(height: 1)
                    if let notice = model.notice {
                        NoticeBar(text: notice.text, kind: notice.kind) { model.notice = nil }
                    }
                    Group {
                        if let flow = flow(for: screen) {
                            flow
                        } else {
                            switch screen {
                            case .overview: OverviewView()
                            case .recommendations: CleanUpView()
                            case .bigFiles: BigFilesView()
                            case .memory: MemoryView()
                            case .history: HistoryView()
                            case .settings: SettingsView()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.ink)
        .background(Theme.canvas)
        .frame(minWidth: Theme.Size.minWindow.width, minHeight: Theme.Size.minWindow.height)
        .ignoresSafeArea()
        .sheet(isPresented: $model.showSetup) { SetupView().themed(model) }
        .sheet(isPresented: $model.showTrashConfirm) { TrashConfirmView().themed(model) }
    }

    /// The welcome pages, first scan, scanning and "interrupted" screens that replace a page while there are no results.
    private func flow(for screen: Screen) -> AnyView? {
        guard !screen.worksWithoutScan, model.result == nil else { return nil }
        if model.scanning { return AnyView(ScanningFlow()) }
        if model.scanProblem == .interrupted { return AnyView(InterruptedFlow()) }
        if !model.onboardingDone { return AnyView(OnboardingFlow()) }
        return AnyView(FirstScanFlow())
    }

    private func badge(for screen: Screen) -> String? {
        guard screen == .recommendations, model.safeTotal > 0 else { return nil }
        return ByteFormat.string(model.safeTotal)
    }
}

// MARK: - Toolbar

/// The 54 pt bar on top of every page: sidebar button, title, scan status and the scan button.
private struct ToolbarBar: View {
    @Environment(AppModel.self) private var model
    let screen: Screen
    @Binding var showSidebar: Bool

    var body: some View {
        HStack(spacing: 14) {
            // Room for the window's traffic-light buttons when the sidebar is hidden.
            if !showSidebar { Color.clear.frame(width: 58, height: 1) }
            Button {
                showSidebar.toggle()
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 25, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show or hide the sidebar (⌃⌘S)")
            .keyboardShortcut("s", modifiers: [.command, .control])
            .accessibilityLabel("Toggle sidebar")
            Text(screen.title).font(.system(size: 14, weight: .semibold))
            Spacer(minLength: 8)
            ScanStatus()
            if model.scanning {
                Button("Stop Scan", systemImage: "stop.circle") { model.cancelScan() }
                    .buttonStyle(QuietStyle())
                    .help("Stop the scan. Your earlier results stay.")
            } else if screen != .settings && screen != .memory {
                Button(model.result == nil ? "Scan" : "Scan Again", systemImage: "arrow.clockwise") { model.scan() }
                    .buttonStyle(QuietStyle())
                    .help("Look through your home folder and Applications again (⌘R)")
            }
        }
        .padding(.horizontal, 20)
        .frame(height: Theme.Size.toolbarHeight)
        .background(Theme.surface)
        .background(WindowDragArea())
    }
}

/// What the last scan did, in one short line.
private struct ScanStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.scanning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(
                        "Scanning · \(model.progressFiles.formatted()) files · \(ByteFormat.string(model.progressBytes))"
                    )
                }
                .help(model.progressPath.isEmpty ? "Scanning…" : model.shortPath(model.progressPath))
            } else if let result = model.result {
                HStack(spacing: 6) {
                    Text("Scanned \(result.date.formatted(.relative(presentation: .named)))")
                    if !result.skipped.isEmpty {
                        Text("· \(result.skipped.count) private")
                            .foregroundStyle(Theme.yourCall)
                            .help(
                                model.hasFullDiskAccess
                                    ? "macOS keeps \(result.skipped.count) folders private even with Full Disk Access."
                                    : "Turn on Full Disk Access to include \(result.skipped.count) private folders.")
                    }
                }
                .help("\(result.root.fileCount.formatted()) files in \(Int(result.duration.rounded())) seconds")
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Theme.muted)
        .monospacedDigit()
        .lineLimit(1)
        .truncationMode(.middle)
        .accessibilityElement(children: .combine)
    }
}

/// Lets the window be dragged by the bar, since the system title bar is hidden.
private struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }

    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Sidebar

/// The sidebar: app name, grouped screens, disk meter, Full Disk Access status and Settings.
struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    let badge: (Screen) -> String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The window's traffic lights sit here.
            Color.clear.frame(height: 53)
            HStack(spacing: 10) {
                AppMark()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mac Space").font(.system(size: 16, weight: .bold)).tracking(-0.3)
                    Text("Macintosh HD").font(.system(size: 11)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 26)
            .accessibilityElement(children: .combine)
            sectionTitle("Storage")
            ForEach([Screen.overview, .recommendations, .bigFiles]) { NavRow(screen: $0, badge: badge($0)) }
            sectionTitle("Activity").padding(.top, 19)
            ForEach([Screen.memory, .history]) { NavRow(screen: $0, badge: badge($0)) }
            Spacer(minLength: 12)
            DiskMeter()
            Divider().padding(.bottom, 10)
            NavRow(screen: .settings, badge: nil)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
    }

    private func sectionTitle(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .padding(.leading, 11)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The app icon, or a tile with a drive symbol when running outside an app bundle.
private struct AppMark: View {
    @Environment(\.appAccent) private var accent

    var body: some View {
        if Bundle.main.bundleIdentifier != nil {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(
                    LinearGradient(colors: [accent, accent.opacity(0.8)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .accessibilityHidden(true)
        }
    }
}

private struct NavRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    @State private var hover = false
    let screen: Screen
    let badge: String?

    var body: some View {
        let active = (model.screen ?? .overview) == screen
        Button {
            model.screen = screen
        } label: {
            HStack(spacing: 9) {
                Image(systemName: screen.icon).font(.system(size: 15, weight: .medium)).frame(width: 20)
                Text(screen.title).font(.system(size: 13, weight: active ? .semibold : .medium))
                Spacer(minLength: 0)
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .contentShape(Rectangle())
            .foregroundStyle(active ? accent : Theme.ink)
            .background(
                active ? accent.opacity(0.12) : Color.primary.opacity(hover ? 0.05 : 0),
                in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .padding(.vertical, 1)
        .onHover { hover = $0 }
        .keyboardShortcut(screen.shortcutKey, modifiers: .command)
        .help("\(screen.title) (⌘\((Screen.allCases.firstIndex(of: screen) ?? 0) + 1))")
        .accessibilityLabel(screen.title + (badge.map { ", \($0) to review" } ?? ""))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Disk meter and Full Disk Access status at the bottom of the sidebar.
private struct DiskMeter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let disk = model.disk, disk.total > 0 {
                HStack {
                    Text("\(ByteFormat.string(disk.free)) free").fontWeight(.medium)
                    Spacer()
                    Text(ByteFormat.string(disk.total)).foregroundStyle(Theme.muted)
                }
                .font(.system(size: 11))
                .monospacedDigit()
                UsageBar(fraction: Double(disk.used) / Double(disk.total), color: accent)
                    .accessibilityHidden(true)
            }
            if model.hasFullDiskAccess {
                Label("Full Disk Access is on", systemImage: "lock.open.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            } else {
                Button {
                    model.showSetup = true
                } label: {
                    Label("Turn on Full Disk Access", systemImage: "exclamationmark.lock.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.yourCall)
                .help("Without it, macOS hides some folders and sizes come out too small.")
            }
        }
        .padding(.horizontal, 11)
        .padding(.bottom, 16)
    }
}
