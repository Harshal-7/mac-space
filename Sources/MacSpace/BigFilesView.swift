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

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Files bigger than")
                Picker("Files bigger than", selection: $limitMB) {
                    ForEach(limits, id: \.self) { mb in
                        Text(mb >= 1000 ? "\(mb / 1000) GB" : "\(mb) MB").tag(mb)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                Text("\(files.count) files · \(ByteFormat.string(files.reduce(0) { $0 + $1.size }))")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(14)

            Table(files, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Name", value: \.name) { file in
                    Label(file.name, systemImage: icon(for: file.name))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .width(min: 180, ideal: 280)
                TableColumn("Size", value: \.size) { file in
                    Text(ByteFormat.string(file.size)).monospacedDigit()
                }
                .width(min: 70, ideal: 90)
                TableColumn("Last changed", value: \.changed) { file in
                    Text(file.modified.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "–")
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 110)
                TableColumn("Folder", value: \.folder) { file in
                    Text(model.shortPath(file.folder))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
            }
            .contextMenu(forSelectionType: FileItem.ID.self) { ids in
                let items = files.filter { ids.contains($0.id) }
                Button("Show in Finder") { items.forEach { model.showInFinder($0.path) } }
                Button("Move to Trash…") { model.askToTrash(items) }
                    .disabled(items.contains { model.blockReason($0.path) != nil })
            } primaryAction: { ids in
                files.filter { ids.contains($0.id) }.forEach { model.showInFinder($0.path) }
            }
            .overlay {
                if files.isEmpty {
                    ContentUnavailableView(
                        "No files that big", systemImage: "checkmark.circle",
                        description: Text("Try a smaller limit above."))
                }
            }

            HStack {
                Text(
                    chosen.isEmpty
                        ? "Select files to act on them. Double-click shows the file in Finder."
                        : "\(chosen.count) selected · \(ByteFormat.string(chosen.reduce(0) { $0 + $1.size }))"
                )
                .foregroundStyle(.secondary)
                Spacer()
                Button("Show in Finder") { chosen.forEach { model.showInFinder($0.path) } }
                    .disabled(chosen.isEmpty)
                Button("Move to Trash…") { model.askToTrash(chosen) }
                    .disabled(chosen.isEmpty)
            }
            .padding(12)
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
