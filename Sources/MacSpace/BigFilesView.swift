import MacSpaceCore
import SwiftUI

struct BigFilesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    @AppStorage("bigFileLimitMB") private var limitMB = 500
    @State private var query = ""
    @State private var sort = BigFileSort.size
    @State private var ascending = false
    @State private var selection = Set<String>()

    var body: some View {
        let all = model.result?.bigFiles ?? []
        let files = BigFileFilter.apply(all, limitMB: limitMB, query: query, sort: sort, ascending: ascending)
        let chosen = files.filter { selection.contains($0.id) && model.blockReason($0.path) == nil }
        let totalSize = files.reduce(Int64(0)) { $0 + $1.size }

        VStack(alignment: .leading, spacing: 0) {
            PageHeading("Big Files", "Find large files and inspect their details before choosing what to move.")
                .padding(.horizontal, Theme.Space.page).padding(.top, Theme.Space.page).padding(.bottom, 20)
            controls(count: files.count, total: totalSize)
            if files.isEmpty {
                ContentUnavailableView {
                    Label("No matching files", systemImage: "doc.text.magnifyingglass")
                } description: {
                    Text(
                        all.isEmpty
                            ? "No file in your home folder or Applications is bigger than 100 MB. You can put files back from History."
                            : "Try a smaller size or a different name.")
                } actions: {
                    if !all.isEmpty {
                        Button("Reset filters") {
                            limitMB = BigFileLimits.megabytes[0]
                            query = ""
                        }
                        .buttonStyle(QuietStyle())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(files)
            }
            ReviewFooter(
                count: chosen.count, amount: ByteFormat.string(chosen.reduce(0) { $0 + $1.size }),
                clear: { selection = [] },
                review: { model.askToTrash(chosen) }
            ) {
                Button("Show in Finder") { chosen.forEach { model.showInFinder($0.path) } }
                    .buttonStyle(QuietStyle())
                    .disabled(chosen.isEmpty)
            }
        }
        // A file that is no longer listed (smaller size, new search, moved away) can't stay selected.
        .onChange(of: files.map(\.id), initial: true) {
            let visible = Set(files.filter { model.blockReason($0.path) == nil }.map(\.id))
            if !selection.isSubset(of: visible) { selection.formIntersection(visible) }
        }
    }

    private func controls(count: Int, total: Int64) -> some View {
        HStack(spacing: 10) {
            Picker("At least", selection: $limitMB) {
                ForEach(BigFileLimits.megabytes, id: \.self) { Text(BigFileLimits.label($0)).tag($0) }
            }
            .fixedSize()
            Spacer(minLength: 6)
            Text("\(count) \(count == 1 ? "file" : "files") · \(ByteFormat.string(total))")
                .font(.callout).monospacedDigit().foregroundStyle(Theme.muted)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("Search files or folders", text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search files or folders")
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .frame(width: 204)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.line))
        }
        .padding(.horizontal, Theme.Space.page).padding(.bottom, 16)
    }

    private func sortButton(_ column: BigFileSort) -> some View {
        Button {
            if sort == column {
                ascending.toggle()
            } else {
                sort = column
                ascending = column == .name
            }
        } label: {
            HStack(spacing: 4) {
                Text(column.rawValue)
                if sort == column {
                    Image(systemName: ascending ? "arrow.up" : "arrow.down").font(.system(size: 10, weight: .semibold))
                }
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(sort == column ? Theme.ink : Theme.muted)
        }
        .buttonStyle(.plain)
        .help("Sort by \(column.rawValue.lowercased())")
        .accessibilityLabel("Sort by \(column.rawValue.lowercased())")
        .accessibilityValue(sort == column ? (ascending ? "Ascending" : "Descending") : "")
    }

    private func list(_ files: [FileItem]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Color.clear.frame(width: 18, height: 1)
                sortButton(.name).frame(maxWidth: .infinity, alignment: .leading)
                sortButton(.size).frame(width: 80, alignment: .trailing)
                sortButton(.date).frame(width: 114, alignment: .trailing)
                Color.clear.frame(width: 24, height: 1)
            }
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(Theme.muted.opacity(0.045))
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(files) { file in
                        if file.id != files.first?.id { Divider().padding(.horizontal, 16) }
                        BigFileRow(file: file, selection: $selection)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
        .padding(.horizontal, Theme.Space.page).padding(.bottom, 18)
    }
}

private struct BigFileRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appAccent) private var accent
    let file: FileItem
    @Binding var selection: Set<String>

    var body: some View {
        let blocked = model.blockReason(file.path)
        let picked = selection.contains(file.id)
        HStack(spacing: 12) {
            Group {
                if let blocked {
                    Image(systemName: "lock.fill").foregroundStyle(Theme.muted)
                        .help(blocked)
                        .accessibilityLabel("Unavailable: \(blocked)")
                } else {
                    CheckBox(state: picked ? .on : .off, label: file.name) { toggle() }
                }
            }
            .frame(width: 18)
            Button {
                if blocked == nil { toggle() }
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: icon(for: file.name))
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(file.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                        Text(model.shortPath(file.folder)).font(.callout).foregroundStyle(Theme.muted)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(blocked != nil)
            .help(blocked ?? model.shortPath(file.path))
            .accessibilityHidden(true)
            SizeText(bytes: file.size).frame(width: 80, alignment: .trailing)
            Text(file.modified.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "–")
                .foregroundStyle(Theme.muted)
                .frame(width: 114, alignment: .trailing)
            InfoPopover(title: file.name) { details(blocked: blocked) }
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .background(picked ? accent.opacity(0.095) : Color.clear)
        .contextMenu {
            Button("Show in Finder") { model.showInFinder(file.path) }
            Button("Move to Trash") { model.askToTrash([file]) }.disabled(blocked != nil)
            if let blocked { Text(blocked) }
        }
    }

    private func toggle() {
        if picked { selection.remove(file.id) } else { selection.insert(file.id) }
    }

    private var picked: Bool { selection.contains(file.id) }

    private func details(blocked: String?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: icon(for: file.name)).font(.title2).foregroundStyle(.tint)
                Text(file.name).font(.headline).lineLimit(2)
            }
            Divider()
            HStack {
                SizeText(bytes: file.size, font: .system(size: 13, weight: .medium))
                Spacer()
                if let date = file.modified {
                    Text(date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
                }
            }
            Text(model.shortPath(file.path)).font(.callout).textSelection(.enabled).lineLimit(1...4)
            if let blocked {
                Label(blocked, systemImage: "lock.fill").font(.callout).foregroundStyle(Theme.yourCall)
                    .lineLimit(1...4)
            } else {
                Label("Only move this if you no longer need it.", systemImage: "person")
                    .font(.callout).foregroundStyle(Theme.yourCall)
            }
            HStack {
                Button("Show in Finder") { model.showInFinder(file.path) }.buttonStyle(QuietStyle())
                Button("Move to Trash") { model.askToTrash([file]) }.buttonStyle(QuietStyle()).disabled(blocked != nil)
            }
        }
    }

    private func icon(for name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "mp4", "mov", "mkv", "avi", "m4v", "webm": return "film.fill"
        case "zip", "tar", "gz", "tgz", "rar", "7z", "xz": return "doc.zipper"
        case "dmg", "iso", "pkg", "img": return "opticaldiscdrive.fill"
        case "jpg", "jpeg", "png", "heic", "raw", "psd": return "photo.fill"
        case "mp3", "wav", "aiff", "flac", "m4a": return "waveform"
        case "pdf": return "doc.richtext.fill"
        default: return "doc.fill"
        }
    }
}
