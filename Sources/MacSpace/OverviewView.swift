import Charts
import MacSpaceCore
import SwiftUI

/// One slice of the ring: a kept child folder or file, or "Smaller items".
struct Slice: Identifiable {
    let id: String
    let name: String
    let size: Int64
    let color: Color
    let node: FolderNode?
}

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.ringPalette) private var palette
    @State private var currentPath = ""  // "" is the top: Home + Applications
    @State private var hovered: String?

    var body: some View {
        if let result = model.result {
            let node = result.root.find(path: currentPath) ?? result.root
            let slices = slices(for: node)
            Page {
                PageIntro(text: Screen.overview.intro)
                DiskCard()
                Card {
                    HStack(spacing: Theme.Space.s) {
                        if node !== result.root {
                            IconButton(title: "Back", systemImage: "chevron.left") {
                                goUp(from: node, root: result.root)
                            }
                        }
                        Breadcrumb(root: result.root, current: node) { currentPath = $0 }
                        Spacer(minLength: Theme.Space.s)
                        SizeText(bytes: node.size, font: .title3.weight(.semibold))
                    }
                    // Always side by side: switching layouts mid-resize made the sidebar animation jump.
                    HStack(alignment: .top, spacing: Theme.Space.xl) {
                        RingChart(node: node, slices: slices, hovered: $hovered) { open($0.node) }
                            .frame(width: 220, height: 220)
                        FolderList(node: node, slices: slices, hovered: $hovered) { open($0) }
                            .frame(minWidth: 300)
                    }
                }
            }
            .onChange(of: result.date) { currentPath = "" }
        }
    }

    private func open(_ node: FolderNode?) {
        guard let node, node.isDirectory, !node.children.isEmpty else { return }
        hovered = nil
        currentPath = node.path
    }

    private func goUp(from node: FolderNode, root: FolderNode) {
        // Home and Applications sit right under the top, so going up from them goes to the top.
        let parent = (node.path as NSString).deletingLastPathComponent
        currentPath = root.find(path: parent) == nil ? "" : parent
    }

    private func slices(for node: FolderNode) -> [Slice] {
        let top = node.children.prefix(palette.count)
        var slices = top.enumerated().map { index, child in
            Slice(
                id: child.path, name: model.displayName(child), size: child.size, color: palette[index], node: child)
        }
        let rest = node.children.dropFirst(palette.count).reduce(node.otherSize) { $0 + $1.size }
        if rest > 0 {
            slices.append(Slice(id: "other", name: "Smaller items", size: rest, color: Theme.neutral, node: nil))
        }
        return slices
    }
}

extension AppModel {
    func displayName(_ node: FolderNode) -> String {
        if node.path.isEmpty { return "Your Mac" }
        if node.path == home { return "Home" }
        return node.name
    }
}

// MARK: - Disk

struct DiskCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent

    var body: some View {
        if let disk = model.disk, disk.total > 0 {
            let trash = min(model.trashSize, disk.used)
            Card {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text("\(ByteFormat.string(disk.free)) free")
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                    Text("of \(ByteFormat.string(disk.total))").foregroundStyle(.secondary)
                    Spacer(minLength: Theme.Space.s)
                    if model.safeTotal > 0 {
                        Button("Free up \(ByteFormat.string(model.safeTotal)) safely") {
                            model.screen = .recommendations
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                GeometryReader { geo in
                    let width = geo.size.width
                    HStack(spacing: 2) {
                        Rectangle().fill(accent)
                            .frame(width: width * CGFloat(disk.used - trash) / CGFloat(disk.total))
                        if trash > 0 {
                            Rectangle().fill(Theme.danger)
                                .frame(width: max(3, width * CGFloat(trash) / CGFloat(disk.total)))
                        }
                        Rectangle().fill(Color.primary.opacity(0.08))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.bar))
                }
                .frame(height: 12)
                HStack(spacing: Theme.Space.l) {
                    LegendItem(color: accent, text: "Used \(ByteFormat.string(disk.used - trash))")
                    if trash > 0 {
                        LegendItem(color: Theme.danger, text: "In the Trash \(ByteFormat.string(trash))")
                            .help("This space comes back once you empty the Trash in Finder.")
                    }
                    LegendItem(color: Color.primary.opacity(0.15), text: "Free \(ByteFormat.string(disk.free))")
                }
                .font(.callout)
                if let scanned = model.result?.root.size, disk.used > scanned {
                    Label(
                        "Your folders and apps use \(ByteFormat.string(scanned)). The other \(ByteFormat.string(disk.used - scanned)) is macOS itself and system data it manages; Mac Space leaves that alone.",
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Breadcrumb

struct Breadcrumb: View {
    @Environment(AppModel.self) private var model
    let root: FolderNode
    let current: FolderNode
    let go: (String) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(chain().enumerated()), id: \.element.path) { index, node in
                if index > 0 {
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                }
                Button(model.displayName(node)) { go(node.path) }
                    .buttonStyle(.plain)
                    .font(node === current ? .headline : .body)
                    .foregroundStyle(node === current ? .primary : .secondary)
                    .lineLimit(1)
            }
        }
    }

    /// From the top down to the current folder.
    private func chain() -> [FolderNode] {
        var nodes = [root]
        var node = root
        while node !== current,
            let next = node.children.first(where: { current.path == $0.path || current.path.hasPrefix($0.path + "/") })
        {
            nodes.append(next)
            node = next
        }
        return nodes
    }
}

// MARK: - Ring chart

struct RingChart: View {
    @Environment(AppModel.self) private var model
    let node: FolderNode
    let slices: [Slice]
    @Binding var hovered: String?
    let open: (Slice) -> Void

    private let innerRatio: CGFloat = 0.6

    var body: some View {
        let focus = slices.first { $0.id == hovered }
        Chart(slices) { slice in
            SectorMark(angle: .value("Size", Double(slice.size)), innerRadius: .ratio(innerRatio), angularInset: 1.2)
                .cornerRadius(3)
                .foregroundStyle(slice.color)
                .opacity(hovered == nil || hovered == slice.id ? 1 : 0.3)
        }
        .chartLegend(.hidden)
        .overlay {
            VStack(spacing: 2) {
                Text(focus?.name ?? model.displayName(node))
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                SizeText(bytes: focus?.size ?? node.size, font: .system(.title2, design: .rounded).weight(.semibold))
                if let focus, focus.node?.isDirectory == true, focus.node?.children.isEmpty == false {
                    Text("Click to open").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(width: 130)
            .allowsHitTesting(false)
        }
        .overlay {
            // Our own hit test: hovering highlights a slice and a click opens it.
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point): hovered = slice(at: point, in: geo.size)?.id
                        case .ended: hovered = nil
                        }
                    }
                    .onTapGesture { point in
                        if let slice = slice(at: point, in: geo.size) { open(slice) }
                    }
            }
        }
        .accessibilityLabel("Chart of the biggest items in \(model.displayName(node))")
    }

    /// Slices start at 12 o'clock and go clockwise.
    private func slice(at point: CGPoint, in size: CGSize) -> Slice? {
        let radius = min(size.width, size.height) / 2
        let dx = point.x - size.width / 2
        let dy = point.y - size.height / 2
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance <= radius, distance >= radius * innerRatio else { return nil }
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let total = slices.reduce(Int64(0)) { $0 + $1.size }
        guard total > 0 else { return nil }
        let target = Double(angle) / (2 * .pi) * Double(total)
        var running: Double = 0
        for slice in slices {
            running += Double(slice.size)
            if target <= running { return slice }
        }
        return slices.last
    }
}

// MARK: - List beside the chart

struct FolderList: View {
    let node: FolderNode
    let slices: [Slice]
    @Binding var hovered: String?
    let open: (FolderNode) -> Void

    var body: some View {
        let colors = Dictionary(uniqueKeysWithValues: slices.map { ($0.id, $0.color) })
        LazyVStack(spacing: 2) {
            ForEach(node.children) { child in
                FolderRow(
                    node: child, parentSize: node.size, color: colors[child.path],
                    isHovered: hovered == child.path, open: { open(child) }
                )
                .onHover { inside in hovered = inside ? child.path : (hovered == child.path ? nil : hovered) }
            }
            if node.otherSize > 0 {
                HStack(spacing: Theme.Space.s) {
                    Circle().fill(Theme.neutral).frame(width: 8, height: 8)
                    Image(systemName: "ellipsis.circle").foregroundStyle(.secondary).frame(width: 20)
                    Text("Smaller items").foregroundStyle(.secondary)
                    Spacer()
                    SizeText(bytes: node.otherSize).foregroundStyle(.secondary)
                    Spacer().frame(width: 52)
                }
                .padding(.horizontal, Theme.Space.s)
                .padding(.vertical, 6)
                .help("Files and folders under 20 MB each, added together.")
            }
        }
    }
}

struct FolderRow: View {
    @Environment(AppModel.self) private var model
    let node: FolderNode
    let parentSize: Int64
    let color: Color?
    let isHovered: Bool
    let open: () -> Void

    var body: some View {
        let canOpen = node.isDirectory && !node.children.isEmpty
        let blocked = model.blockReason(node.path)
        HStack(spacing: Theme.Space.s) {
            Circle().fill(color ?? .clear).frame(width: 8, height: 8)
            Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                .foregroundStyle(node.isDirectory ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 20)
            Text(model.displayName(node))
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
            if canOpen {
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            Spacer(minLength: Theme.Space.s)
            UsageBar(fraction: Double(node.size) / Double(max(parentSize, 1)), color: color ?? Theme.neutral)
                .frame(width: 56)
            SizeText(bytes: node.size).frame(width: 74, alignment: .trailing)
            IconButton(title: "Show in Finder", systemImage: "magnifyingglass") { model.showInFinder(node.path) }
            IconButton(
                title: blocked ?? "Move to Trash", systemImage: blocked == nil ? "trash" : "lock.fill",
                disabled: blocked != nil
            ) { model.askToTrash([node.asItem]) }
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control).fill(isHovered ? Theme.rowHover : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture { if canOpen { open() } }
        .help(canOpen ? "Open \(model.shortPath(node.path))" : model.shortPath(node.path))
        .contextMenu {
            if canOpen { Button("Open") { open() } }
            Button("Show in Finder") { model.showInFinder(node.path) }
            Button("Move to Trash") { model.askToTrash([node.asItem]) }.disabled(blocked != nil)
        }
    }
}
