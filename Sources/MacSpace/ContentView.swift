import MacSpaceCore
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case overview, recommendations, bigFiles, memory, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .recommendations: return "Recommendations"
        case .bigFiles: return "Big files"
        case .memory: return "Memory"
        case .history: return "History"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "chart.pie"
        case .recommendations: return "sparkles"
        case .bigFiles: return "doc.richtext"
        case .memory: return "memorychip"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var screen: Screen? = .overview

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(Screen.allCases, selection: $screen) { item in
                Label(item.title, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
            .safeAreaInset(edge: .bottom) { AccessBadge() }
        } detail: {
            VStack(spacing: 0) {
                if let notice = model.notice, !notice.isEmpty {
                    NoticeBar(text: notice) { model.notice = nil }
                }
                Group {
                    if screen == .memory {
                        MemoryView()
                    } else if model.result == nil && !model.scanning {
                        FirstScanView()
                    } else {
                        switch screen ?? .overview {
                        case .overview: OverviewView()
                        case .recommendations: RecommendationsView()
                        case .bigFiles: BigFilesView()
                        case .memory: MemoryView()
                        case .history: HistoryView()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                ScanStatusBar()
            }
            .navigationTitle((screen ?? .overview).title)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if model.scanning {
                        Button("Stop", systemImage: "stop.circle") { model.cancelScan() }
                    } else {
                        Button("Scan", systemImage: "arrow.clockwise") { model.scan() }
                            .help("Scan your home folder and Applications again (⌘R)")
                    }
                }
            }
        }
        .sheet(isPresented: $model.showSetup) { SetupView() }
        .sheet(isPresented: $model.showTrashConfirm) { TrashConfirmView() }
    }
}

/// Shown before the first scan.
struct FirstScanView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "internaldrive")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.tint)
            Text("See what fills your Mac")
                .font(.title2.weight(.semibold))
            Text(
                "Mac Space looks through your home folder and Applications, then shows the biggest folders and files. It only reads sizes, never what's inside your files, and nothing is removed without you saying so."
            )
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .frame(maxWidth: 440)
            Button("Scan my Mac") { model.scan() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            if let disk = model.disk {
                Text("\(ByteFormat.string(disk.free)) free of \(ByteFormat.string(disk.total))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(40)
    }
}

struct ScanStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            if model.scanning {
                ProgressView().controlSize(.small)
                Text("Scanning… \(model.progressFiles.formatted()) files, \(ByteFormat.string(model.progressBytes))")
                    .monospacedDigit()
                Text(model.shortPath(model.progressPath))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.tertiary)
            } else if let result = model.result {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.secondary)
                Text(
                    "Scanned \(result.date.formatted(.relative(presentation: .named))) in \(Int(result.duration.rounded())) s · \(result.root.fileCount.formatted()) files"
                )
                if !result.skipped.isEmpty {
                    Text("· couldn't read \(result.skipped.count) folders")
                        .foregroundStyle(.orange)
                        .help(
                            model.hasFullDiskAccess
                                ? "macOS keeps these private." : "Turn on Full Disk Access to include them.")
                }
            }
            Spacer()
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
    }
}

struct NoticeBar: View {
    let text: String
    let close: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: "info.circle")
            Text(text).textSelection(.enabled)
            Spacer()
            Button("Close", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .padding(10)
        .background(.teal.opacity(0.12))
    }
}

/// Small line in the sidebar that says whether Full Disk Access is on.
struct AccessBadge: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.hasFullDiskAccess {
            Label("Full Disk Access on", systemImage: "lock.open")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(10)
        } else {
            Button {
                model.showSetup = true
            } label: {
                Label("Turn on Full Disk Access", systemImage: "exclamationmark.lock")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.orange)
            .padding(10)
        }
    }
}
