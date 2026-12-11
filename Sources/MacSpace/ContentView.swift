import AppKit
import MacSpaceCore
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case overview, recommendations, bigFiles, memory, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .recommendations: return "Clean Up"
        case .bigFiles: return "Big Files"
        case .memory: return "Memory"
        case .history: return "History"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "chart.pie.fill"
        case .recommendations: return "sparkles"
        case .bigFiles: return "doc.on.doc.fill"
        case .memory: return "memorychip.fill"
        case .history: return "clock.arrow.circlepath"
        }
    }

    /// One line that tells a new user what the screen is for.
    var intro: String {
        switch self {
        case .overview:
            return "What's using space on your Mac. Click a slice or a folder to look inside."
        case .recommendations:
            return "Things Mac Space found that you can clear. Tick what you want gone, then move it to the Trash."
        case .bigFiles:
            return "Single files over the size you pick. Double-click a file to show it in Finder."
        case .memory:
            return "How much memory (RAM) your Mac is using, and what's using it. Updates every few seconds."
        case .history:
            return "Everything you've moved to the Trash with Mac Space, so you can put things back."
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    // Kept in sync with model.screen, so buttons elsewhere (like "Free up … safely") can switch screens.
    @State private var selection: Screen? = .overview

    var body: some View {
        @Bindable var model = model
        let screen = model.screen ?? .overview
        NavigationSplitView {
            Sidebar(selection: $selection, badge: badge(for:))
                .navigationSplitViewColumnWidth(240)
                .safeAreaInset(edge: .bottom) { SidebarFooter() }
                // No show/hide button: with five screens the sidebar always fits, and macOS's slide
                // animation pushed the page off the right edge before snapping back.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(spacing: 0) {
                if let notice = model.notice {
                    NoticeBar(text: notice.text, kind: notice.kind) { model.notice = nil }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Group {
                    if screen == .memory {
                        MemoryView()
                    } else if model.result == nil && !model.scanning {
                        FirstScanView()
                    } else if model.result == nil {
                        ScanningView()
                    } else {
                        switch screen {
                        case .overview: OverviewView()
                        case .recommendations: RecommendationsView()
                        case .bigFiles: BigFilesView()
                        case .memory: MemoryView()
                        case .history: HistoryView()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if screen != .memory { ScanStatusBar() }
            }
            .animation(.snappy(duration: 0.25), value: model.notice)
            .navigationTitle(screen.title)
            .navigationSubtitle(subtitle(for: screen))
            .toolbarBackground(.hidden, for: .windowToolbar)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if model.scanning {
                        Button("Stop Scan", systemImage: "stop.circle") { model.cancelScan() }
                            .labelStyle(.titleAndIcon)
                    } else {
                        Button(model.result == nil ? "Scan" : "Scan Again", systemImage: "arrow.clockwise") {
                            model.scan()
                        }
                        .labelStyle(.titleAndIcon)
                        .buttonStyle(PrimaryCapsuleStyle())
                        .help("Look through your home folder and Applications again (⌘R)")
                    }
                }
                .hidesSharedToolbarBackground()
            }
        }
        .onChange(of: selection) { _, new in if let new, model.screen != new { model.screen = new } }
        .onChange(of: model.screen) { _, new in if selection != new { selection = new } }
        .sheet(isPresented: $model.showSetup) { SetupView().themed(model) }
        .sheet(isPresented: $model.showTrashConfirm) { TrashConfirmView().themed(model) }
    }

    private func badge(for screen: Screen) -> String? {
        guard screen == .recommendations, model.safeTotal > 0 else { return nil }
        return ByteFormat.string(model.safeTotal)
    }

    /// The small grey line under the window title, like "1 running" in other Mac apps.
    private func subtitle(for screen: Screen) -> String {
        switch screen {
        case .overview:
            guard let disk = model.disk, disk.total > 0 else { return "" }
            return "\(ByteFormat.string(disk.free)) free"
        case .recommendations:
            return model.safeTotal > 0 ? "\(ByteFormat.string(model.safeTotal)) safe to clear" : ""
        case .bigFiles, .memory, .history:
            return ""
        }
    }
}

/// The sidebar: grouped screens with a soft grey highlight on the open one.
/// Drawn by hand (not a List) so the highlight, sizes and spacing are ours, not the system blue.
struct Sidebar: View {
    @Binding var selection: Screen?
    let badge: (Screen) -> String?
    @Environment(\.appAccent) private var accent

    private let groups: [(String, [Screen])] = [
        ("Disk", [.overview, .recommendations, .bigFiles]),
        ("Mac", [.memory]),
        ("Activity", [.history]),
    ]

    var body: some View {
        // Five screens always fit (the window is at least 620 tall), so no scroll view: it added a big gap on top.
        VStack(alignment: .leading, spacing: 2) {
            ForEach(groups, id: \.0) { name, screens in
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.top, name == groups.first?.0 ? Theme.Space.xs : Theme.Space.l)
                    .padding(.bottom, Theme.Space.xs)
                ForEach(screens) { item in
                    SidebarRow(
                        screen: item, selected: selection == item, badge: badge(item), accent: accent
                    ) { selection = item }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.top, Theme.Space.xs)
    }
}

struct SidebarRow: View {
    let screen: Screen
    let selected: Bool
    let badge: String?
    let accent: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: screen.icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 22)
                Text(screen.title)
                    .font(.system(size: 14, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                        .fixedSize()
                }
            }
            .padding(.horizontal, Theme.Space.s)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color.primary.opacity(selected ? 0.1 : (hovering ? 0.05 : 0)))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .keyboardShortcut(
            KeyEquivalent(Character("\((Screen.allCases.firstIndex(of: screen) ?? 0) + 1)")), modifiers: .command
        )
        .help("\(screen.title) (⌘\((Screen.allCases.firstIndex(of: screen) ?? 0) + 1))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Disk meter and Full Disk Access status at the bottom of the sidebar.
struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let disk = model.disk, disk.total > 0 {
                Text("Macintosh HD").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                UsageBar(fraction: Double(disk.used) / Double(disk.total))
                Text("\(ByteFormat.string(disk.free)) free of \(ByteFormat.string(disk.total))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Divider().padding(.vertical, 2)
            if model.hasFullDiskAccess {
                Label("Full Disk Access is on", systemImage: "lock.open.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    model.showSetup = true
                } label: {
                    Label("Turn on Full Disk Access", systemImage: "exclamationmark.lock.fill")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.yourCall)
                .help("Without it, macOS hides some folders and sizes come out too small.")
            }
        }
        // Lines up with the sidebar rows' icons (12 outside + 8 inside).
        .padding(.horizontal, Theme.Space.m + Theme.Space.s)
        .padding(.vertical, Theme.Space.m)
    }
}

/// Shown before the very first scan.
struct FirstScanView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("See what's filling your Mac")
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
            Text(
                "Mac Space looks through your home folder and Applications, then shows your biggest folders, big files and things that are safe to clear."
            )
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .frame(maxWidth: 460)
            Button("Scan My Mac") { model.scan() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            VStack(spacing: Theme.Space.xs) {
                if let disk = model.disk {
                    Text("\(ByteFormat.string(disk.free)) free of \(ByteFormat.string(disk.total))")
                        .monospacedDigit()
                }
                Label(
                    "Only sizes are read, never what's inside your files. Nothing is removed unless you say so.",
                    systemImage: "lock.shield")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(40)
    }
}

/// Shown while the first scan runs.
struct ScanningView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            ProgressView().controlSize(.large)
            Text("Looking through your Mac…").font(.title3.weight(.semibold))
            Text("\(model.progressFiles.formatted()) files · \(ByteFormat.string(model.progressBytes))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Text("This usually takes under a minute.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct ScanStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if model.scanning {
                ProgressView().controlSize(.small)
                Text("Scanning… \(model.progressFiles.formatted()) files, \(ByteFormat.string(model.progressBytes))")
                    .monospacedDigit()
                Text(model.shortPath(model.progressPath))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.tertiary)
            } else if let result = model.result {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.safe)
                Text(
                    "Last scan \(result.date.formatted(.relative(presentation: .named))) · \(result.root.fileCount.formatted()) files in \(Int(result.duration.rounded())) seconds"
                )
                .lineLimit(1)
                if !result.skipped.isEmpty {
                    Text("· \(result.skipped.count) folders were private")
                        .foregroundStyle(Theme.yourCall)
                        .help(
                            model.hasFullDiskAccess
                                ? "macOS keeps these folders private even with Full Disk Access."
                                : "Turn on Full Disk Access to include them.")
                }
            }
            Spacer(minLength: 0)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, 7)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
