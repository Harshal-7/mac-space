import MacSpaceCore
import SwiftUI

struct BigFilesView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("bigFileLimitMB") private var limitMB = 500
    @State private var selection = Set<FileItem.ID>()
    @State private var sortOrder = [KeyPathComparator(\FileItem.size, order: .reverse)]

    private let limits = [100, 250, 500, 1000, 5000]

    var body: some View {
        let files = (model.result?.bigFiles ?? [])
            .filter { $0.size >= Int64(limitMB) * ByteFormat.megabyte }
            .sorted(using: sortOrder)
        let chosen = files.filter { selection.contains($0.id) }
        let totalSize = files.reduce(Int64(0)) { $0 + $1.size }

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                PageIntro(text: Screen.bigFiles.intro)
                HStack(spacing: Theme.Space.s) {
                    Text("Bigger than")
                    Picker("Bigger than", selection: $limitMB) {
                        ForEach(limits, id: \.self) { mb in
                            Text(mb >= 1000 ? "\(mb / 1000) GB" : "\(mb) MB").tag(mb)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                    Spacer()
                    Text("\(files.count) \(files.count == 1 ? "file" : "files") · \(ByteFormat.string(totalSize))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.vertical, Theme.Space.l)

            Table(files, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Name", value: \.name) { file in
                    Label {
                        Text(file.name).lineLimit(1).truncationMode(.middle)
                    } icon: {
                        Image(systemName: icon(for: file.name)).foregroundStyle(.tint)
                    }
                }
                .width(min: 180, ideal: 300)
                TableColumn("Size", value: \.size) { file in
                    SizeText(bytes: file.size)
                }
                .width(min: 70, ideal: 90)
                TableColumn("Last Changed", value: \.changed) { file in
                    Text(file.modified.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "–")
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 120)
                TableColumn("Where", value: \.folder) { file in
                    Text(model.shortPath(file.folder))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
                // Without a width, this column asked for the longest path's full width and the page spilled
                // out of the window.
                .width(min: 120, ideal: 220)
            }
            .contextMenu(forSelectionType: FileItem.ID.self) { ids in
                let items = files.filter { ids.contains($0.id) }
                Button("Show in Finder") { items.forEach { model.showInFinder($0.path) } }
                Button("Move to Trash") { model.askToTrash(items) }
                    .disabled(items.contains { model.blockReason($0.path) != nil })
            } primaryAction: { ids in
                files.filter { ids.contains($0.id) }.forEach { model.showInFinder($0.path) }
            }
            .overlay {
                if files.isEmpty {
                    ContentUnavailableView(
                        "No files that big", systemImage: "checkmark.circle",
                        description: Text("Pick a smaller size above."))
                }
            }

            ActionBar {
                Text(
                    chosen.isEmpty
                        ? "Select files to act on them. Hold ⌘ to select more than one."
                        : "\(chosen.count) selected · \(ByteFormat.string(chosen.reduce(0) { $0 + $1.size }))"
                )
                .foregroundStyle(.secondary)
                .monospacedDigit()
            } trailing: {
                Button("Show in Finder") { chosen.forEach { model.showInFinder($0.path) } }
                    .buttonStyle(BarButtonStyle())
                    .disabled(chosen.isEmpty)
                Button("Move to Trash", systemImage: "trash") { model.askToTrash(chosen) }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(BarButtonStyle(prominent: true))
                    .disabled(chosen.isEmpty)
            }
        }
        .onChange(of: model.result?.bigFiles.count) {
            selection = selection.filter { id in model.result?.bigFiles.contains { $0.id == id } == true }
        }
    }

    private func icon(for name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "mp4", "mov", "mkv", "avi", "m4v", "webm": return "film"
        case "zip", "tar", "gz", "tgz", "rar", "7z", "xz": return "doc.zipper"
        case "dmg", "iso", "pkg", "img": return "opticaldiscdrive"
        case "jpg", "jpeg", "png", "heic", "raw", "psd": return "photo"
        case "mp3", "wav", "aiff", "flac", "m4a": return "music.note"
        default: return "doc"
        }
    }
}

extension FileItem {
    /// Sortable date (Table sorting needs a non-optional value).
    var changed: Date { modified ?? .distantPast }
}
