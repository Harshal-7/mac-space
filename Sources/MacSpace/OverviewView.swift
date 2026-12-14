import MacSpaceCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @State private var currentPath = ""  // "" is the top: Home + Applications

    var body: some View {
        if let result = model.result {
            let node = result.root.find(path: currentPath) ?? result.root
            Page {
                PageHeading(
                    "Your Mac, at a glance",
                    "Macintosh HD  ·  Scanned \(result.date.formatted(.relative(presentation: .named)))")
                DiskSummary(scanned: result.root.size)
                HStack(alignment: .top, spacing: Theme.Space.xl) {
                    FolderBrowser(root: result.root, node: node) { currentPath = $0 }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ReviewCard()
                        .frame(width: 218)
                }
                if model.showStorageTips {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(
                            "System files stay protected. Items in the Trash still use disk space.",
                            systemImage: "checkmark.shield")
                        if !result.skipped.isEmpty {
                            Label(
                                model.hasFullDiskAccess
                                    ? "macOS keeps \(result.skipped.count) folders private, even with Full Disk Access."
                                    : "\(result.skipped.count) folders were private. Turn on Full Disk Access to include them.",
                                systemImage: "lock")
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                }
            }
            .onChange(of: result.date) { currentPath = "" }
        }
    }
}

extension AppModel {
    func displayName(_ node: FolderNode) -> String {
        if node.path.isEmpty { return "Your folders & apps" }
        if node.path == home { return "Home" }
        return node.name
    }
}

// MARK: - Disk

private struct DiskSummary: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    let scanned: Int64

    var body: some View {
        if let disk = model.disk, disk.total > 0 {
            let split = StorageBreakdown(disk: disk, scanned: scanned, trash: model.trashSize)
            Surface(spacing: 16) {
                HStack(alignment: .center) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(ByteFormat.string(disk.free))
                            .font(.system(size: 27, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("free of \(ByteFormat.string(disk.total))").foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Label(
                        "\(Int((Double(disk.used) / Double(disk.total) * 100).rounded()))% used",
                        systemImage: "internaldrive"
                    )
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
                Ribbon(parts: [
                    RibbonPart(title: "Folders & apps", bytes: split.folders, color: accent),
                    RibbonPart(title: "System & other", bytes: split.other, color: Theme.otherSlice),
                    RibbonPart(title: "Trash", bytes: split.trash, color: Theme.yourCall),
                    RibbonPart(title: "Free", bytes: split.free, color: Theme.freeSlice),
                ])
                if split.other > 0 {
                    Label(
                        "Your folders and apps use \(ByteFormat.string(split.scanned)). The other \(ByteFormat.string(split.other)) is macOS itself and system data it manages; Mac Space leaves that alone.",
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1...3)
                }
            }
            .help(split.trash > 0 ? "Items in the Trash use space until you empty it in Finder." : "")
        }
    }
}

// MARK: - Folders

private struct FolderBrowser: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    let root: FolderNode
    let node: FolderNode
    let go: (String) -> Void
    @State private var inspected: String?

    var body: some View {
        let biggest = max(node.children.first?.size ?? 0, node.otherSize)
        VStack(alignment: .leading, spacing: 0) {
            header
            if node !== root { breadcrumb }
            ForEach(node.children) { child in
                FolderRow(node: child, biggest: biggest, inspected: $inspected) { open($0) }
                Rectangle().fill(Theme.line).frame(height: 1)
            }
            if node.otherSize > 0 {
                SmallerItemsRow(size: node.otherSize, biggest: biggest)
                Rectangle().fill(Theme.line).frame(height: 1)
            }
            if node.children.isEmpty && node.otherSize == 0 {
                Text("Nothing big in here.").foregroundStyle(.secondary).padding(.vertical, 20)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if node !== root {
                Button {
                    goUp()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 23, height: 23)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .help("Back to the enclosing folder")
                .accessibilityLabel("Back to the enclosing folder")
                .keyboardShortcut("[", modifiers: .command)
            }
            Text(model.displayName(node)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            SizeText(bytes: node.size, font: .system(size: 13, weight: .medium)).foregroundStyle(Theme.muted)
        }
        .font(.system(size: 17, weight: .semibold))
        .frame(height: 26)
        .padding(.bottom, 9)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var breadcrumb: some View {
        HStack(spacing: 5) {
            let chain = chain()
            ForEach(Array(chain.enumerated()), id: \.element.path) { index, crumb in
                if index > 0 { Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)) }
                if crumb === node {
                    Text(model.displayName(crumb)).lineLimit(1).truncationMode(.middle)
                } else {
                    Button(crumb === root ? "Your Mac" : model.displayName(crumb)) { go(crumb.path) }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                }
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.muted)
        .padding(.bottom, 8)
    }

    private func open(_ child: FolderNode) {
        guard child.isDirectory, !child.children.isEmpty else { return }
        inspected = nil
        go(child.path)
    }

    private func goUp() {
        // Home and Applications sit right under the top, so going up from them goes to the top.
        let parent = (node.path as NSString).deletingLastPathComponent
        go(root.find(path: parent) == nil ? "" : parent)
    }

    /// From the top down to the current folder.
    private func chain() -> [FolderNode] {
        var nodes = [root]
        var walk = root
        while walk !== node,
            let next = walk.children.first(where: { node.path == $0.path || node.path.hasPrefix($0.path + "/") })
        {
            nodes.append(next)
            walk = next
        }
        return nodes
    }
}

private func symbol(for node: FolderNode, home: String) -> String {
    if node.path == home { return "house.fill" }
    if node.path.hasSuffix(".app") { return "app.fill" }
    switch node.name {
    case "Applications": return "square.grid.2x2.fill"
    case "Downloads": return "arrow.down.circle.fill"
    case "Movies": return "film.fill"
    case "Documents": return "doc.fill"
    case "Library": return "books.vertical.fill"
    case "Pictures": return "photo.fill"
    case "Music": return "music.note"
    case "Desktop": return "menubar.dock.rectangle"
    default: return node.isDirectory ? "folder.fill" : "doc.fill"
    }
}

private struct FolderRow: View {
    @Environment(AppModel.self) private var model
    let node: FolderNode
    let biggest: Int64
    @Binding var inspected: String?
    let open: (FolderNode) -> Void
    @State private var hovering = false

    var body: some View {
        let canOpen = node.isDirectory && !node.children.isEmpty
        let blocked = model.blockReason(node.path)
        Button {
            if canOpen { open(node) } else { inspected = node.path }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol(for: node, home: model.home))
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 23)
                Text(model.displayName(node))
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 6)
                UsageBar(fraction: Double(node.size) / Double(max(biggest, 1))).frame(width: 72)
                SizeText(bytes: node.size).frame(width: 64, alignment: .trailing)
                Image(systemName: canOpen ? "chevron.right" : "info.circle")
                    .font(.system(size: canOpen ? 10 : 12, weight: .semibold))
                    .foregroundStyle(hovering ? .primary : .secondary)
                    .frame(width: 14)
            }
            .padding(.horizontal, 8)
            .frame(height: 45)
            .contentShape(Rectangle())
            .background(Color.primary.opacity(hovering ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help((canOpen ? "Open " : "Inspect ") + model.shortPath(node.path))
        .accessibilityLabel("\(model.displayName(node)), \(ByteFormat.string(node.size))")
        .accessibilityHint(canOpen ? "Opens this folder" : "Shows details")
        .accessibilityAction(named: "Show in Finder") { model.showInFinder(node.path) }
        .contextMenu {
            if canOpen { Button("Open") { open(node) } }
            Button("Show in Finder") { model.showInFinder(node.path) }
            Button("Move to Trash") { model.askToTrash([node.asItem]) }.disabled(blocked != nil)
            if let blocked { Text(blocked) }
        }
        .popover(
            isPresented: Binding(get: { inspected == node.path }, set: { if !$0 { inspected = nil } })
        ) {
            FolderInspector(node: node, blocked: blocked) { inspected = nil }
        }
    }
}

private struct SmallerItemsRow: View {
    let size: Int64
    let biggest: Int64

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "ellipsis.circle").font(.system(size: 17)).foregroundStyle(.secondary).frame(width: 23)
            Text("Smaller items").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            Spacer(minLength: 6)
            UsageBar(fraction: Double(size) / Double(max(biggest, 1)), color: Theme.neutral).frame(width: 72)
            SizeText(bytes: size).foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
            Color.clear.frame(width: 14)
        }
        .padding(.horizontal, 8)
        .frame(height: 45)
        .help("Files and folders under 20 MB each, added together.")
        .accessibilityElement(children: .combine)
    }
}

private struct FolderInspector: View {
    @Environment(AppModel.self) private var model
    let node: FolderNode
    let blocked: String?
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(model.displayName(node), systemImage: symbol(for: node, home: model.home))
                .font(.headline).lineLimit(2)
            SizeText(bytes: node.size, font: .title2.weight(.semibold))
            Text(model.shortPath(node.path))
                .font(.callout).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(1...4)
            if let date = node.modified {
                Text("Changed \(date.formatted(date: .abbreviated, time: .omitted))")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let blocked {
                Label(blocked, systemImage: "lock.fill").font(.callout).foregroundStyle(Theme.yourCall).lineLimit(1...4)
            }
            HStack {
                Button("Show in Finder") { model.showInFinder(node.path) }.buttonStyle(QuietStyle())
                Button("Move to Trash") {
                    done()
                    model.askToTrash([node.asItem])
                }
                .buttonStyle(QuietStyle())
                .disabled(blocked != nil)
                Spacer()
                Button("Done", action: done).buttonStyle(PrimaryStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 330, alignment: .leading)
    }
}

// MARK: - Review card

/// The panel beside the folders: how much is ready to review, and the button for it.
private struct ReviewCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let hasSafe = model.safeTotal > 0
        VStack(alignment: .leading, spacing: 13) {
            Image(systemName: hasSafe ? "sparkles" : "checkmark.circle.fill")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 40, height: 40)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            Text(hasSafe ? "\(ByteFormat.string(model.safeTotal)) to review" : "All caught up")
                .font(.system(size: 18, weight: .semibold))
                .lineLimit(1...3)
            Text(
                hasSafe
                    ? "Build files and caches your apps can create again."
                    : "No rebuildable files left to review. You can still check your largest files."
            )
            .font(.system(size: 13))
            .lineSpacing(2)
            .foregroundStyle(Theme.muted)
            .lineLimit(1...6)
            Spacer(minLength: 0)
            Button(hasSafe ? "Review cleanup" : "Browse big files") {
                model.screen = hasSafe ? .recommendations : .bigFiles
            }
            .buttonStyle(PrimaryStyle())
            Text("You choose what goes.").font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
        .padding(19)
        .frame(maxWidth: .infinity, minHeight: 265, alignment: .topLeading)
        .background(
            accent.opacity(scheme == .dark ? 0.15 : 0.085), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}
