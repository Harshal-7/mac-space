import Charts
import MacSpaceCore
import SwiftUI

/// One slice of the ring: a kept child folder/file, or "Smaller items".
struct Slice: Identifiable {
    let id: String
    let name: String
    let size: Int64
    let color: Color
    let node: FolderNode?
}

let slicePalette: [Color] = [.teal, .blue, .indigo, .purple, .pink, .orange, .yellow, .green]

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @State private var currentPath = ""  // "" is the made-up top (Home + Applications)
    @State private var hovered: String?

    var body: some View {
        if let result = model.result {
            let node = result.root.find(path: currentPath) ?? result.root
            VStack(alignment: .leading, spacing: 16) {
                DiskBar()
                Breadcrumb(root: result.root, current: node) { currentPath = $0 }
                HStack(alignment: .top, spacing: 24) {
                    RingChart(node: node, slices: slices(for: node), hovered: $hovered) { slice in
                        open(slice.node)
                    }
                    .frame(width: 300, height: 300)
                    FolderList(node: node, slices: slices(for: node), hovered: $hovered) { child in
                        open(child)
                    }
                }
            }
            .padding(20)
            .onChange(of: result.date) { currentPath = "" }
        }
    }

    private func open(_ node: FolderNode?) {
        guard let node, node.isDirectory, !node.children.isEmpty else { return }
        hovered = nil
        currentPath = node.path
    }

    private func slices(for node: FolderNode) -> [Slice] {
        let top = node.children.prefix(slicePalette.count)
        var slices = top.enumerated().map { index, child in
            Slice(
                id: child.path, name: model.displayName(child), size: child.size,
                color: slicePalette[index], node: child)
        }
        let rest = node.children.dropFirst(slicePalette.count).reduce(node.otherSize) { $0 + $1.size }
        if rest > 0 {
            slices.append(Slice(id: "other", name: "Smaller items", size: rest, color: .gray.opacity(0.45), node: nil))
        }
        return slices
    }
}

extension AppModel {
    func displayName(_ node: FolderNode) -> String {
        if node.path.isEmpty { return "Home + Applications" }
        if node.path == home { return "Home" }
        return node.name
    }
}

// MARK: - Disk bar

struct DiskBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let disk = model.disk, disk.total > 0 {
            let trash = min(model.trashSize, disk.used)
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { geo in
                    let width = geo.size.width
                    HStack(spacing: 0) {
                        Rectangle().fill(.teal)
                            .frame(width: width * CGFloat(disk.used - trash) / CGFloat(disk.total))
                        Rectangle().fill(.orange)
                            .frame(width: width * CGFloat(trash) / CGFloat(disk.total))
                        Rectangle().fill(.quaternary)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .frame(height: 14)
                HStack(spacing: 16) {
                    LegendDot(color: .teal, text: "Used \(ByteFormat.string(disk.used - trash))")
                    if trash > 0 {
                        LegendDot(color: .orange, text: "In Trash \(ByteFormat.string(trash))")
                            .help("Space comes back only after you empty the Trash in Finder.")
                    }
                    LegendDot(color: .gray.opacity(0.4), text: "Free \(ByteFormat.string(disk.free))")
                    if model.safeTotal > 0 {
                        LegendDot(color: .green, text: "Safe to clear \(ByteFormat.string(model.safeTotal))")
                            .help("See Recommendations.")
                    }
                    Spacer()
                    Text("of \(ByteFormat.string(disk.total))").foregroundStyle(.secondary)
                }
                .font(.callout)
                if let scanned = model.result?.root.size, disk.used > scanned {
                    Text(
                        "Your folders and apps: \(ByteFormat.string(scanned)). The other \(ByteFormat.string(disk.used - scanned)) is macOS itself, system data and backups macOS manages. Mac Space leaves those alone."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct LegendDot: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(text).monospacedDigit()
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
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                Button(model.displayName(node)) { go(node.path) }
                    .buttonStyle(.borderless)
                    .fontWeight(node === current ? .semibold : .regular)
                    .foregroundStyle(node === current ? .primary : .secondary)
            }
            Spacer()
            Text(ByteFormat.string(current.size))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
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

    private let innerRatio: CGFloat = 0.58

    var body: some View {
        let focus = slices.first { $0.id == hovered }
        Chart(slices) { slice in
            SectorMark(
                angle: .value("Size", Double(slice.size)),
                innerRadius: .ratio(innerRatio),
                angularInset: 1.2
            )
            .cornerRadius(3)
            .foregroundStyle(slice.color)
            .opacity(hovered == nil || hovered == slice.id ? 1 : 0.35)
        }
        .chartLegend(.hidden)
        .overlay {
            VStack(spacing: 2) {
                Text(focus?.name ?? model.displayName(node))
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(ByteFormat.string(focus?.size ?? node.size))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                if let focus, focus.node?.isDirectory == true, focus.node?.children.isEmpty == false {
                    Text("Click to open").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(width: 150)
            .allowsHitTesting(false)
        }
        .overlay {
            // Our own hit test, so hovering highlights and a click opens the slice under the pointer.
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
        var running: Double = 0
        let target = Double(angle) / (2 * .pi) * Double(total)
        for slice in slices {
            running += Double(slice.size)
            if target <= running { return slice }
        }
        return slices.last
    }
}

// MARK: - List beside the chart

struct FolderList: View {
    @Environment(AppModel.self) private var model
    let node: FolderNode
    let slices: [Slice]
    @Binding var hovered: String?
    let open: (FolderNode) -> Void

    var body: some View {
        let colors = Dictionary(uniqueKeysWithValues: slices.map { ($0.id, $0.color) })
        List {
            ForEach(node.children) { child in
                FolderRow(
                    node: child, parentSize: node.size, color: colors[child.path],
                    isHovered: hovered == child.path, open: { open(child) }
                )
                .onHover { inside in hovered = inside ? child.path : (hovered == child.path ? nil : hovered) }
            }
            if node.otherSize > 0 {
                HStack {
                    Circle().fill(.gray.opacity(0.45)).frame(width: 9, height: 9)
                    Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
                    Text("Smaller items").foregroundStyle(.secondary)
                    Spacer()
                    Text(ByteFormat.string(node.otherSize)).monospacedDigit().foregroundStyle(.secondary)
                }
                .help("Files and folders under 20 MB each, added together.")
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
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
        HStack(spacing: 8) {
            Circle().fill(color ?? .clear).frame(width: 9, height: 9)
            Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                .foregroundStyle(node.isDirectory ? Color.accentColor : .secondary)
            Button(action: open) {
                Text(model.displayName(node))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canOpen)
            .help(canOpen ? "Open \(model.shortPath(node.path))" : model.shortPath(node.path))

            ProgressView(value: Double(node.size), total: Double(max(parentSize, 1)))
                .frame(width: 70)
                .tint(color ?? .gray)
            Text(ByteFormat.string(node.size))
                .monospacedDigit()
                .frame(width: 76, alignment: .trailing)

            Button("Show in Finder", systemImage: "magnifyingglass") { model.showInFinder(node.path) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Show in Finder")
            Button("Move to Trash", systemImage: blocked == nil ? "trash" : "lock") {
                model.askToTrash([node.asItem])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(blocked != nil)
            .help(blocked ?? "Move to Trash")
            .opacity(isHovered || blocked == nil ? 1 : 0.6)
        }
        .padding(.vertical, 2)
    }
}
