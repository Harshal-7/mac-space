import AppKit
import MacSpaceCore
import SwiftUI

/// Live memory numbers. Refreshes every 3 seconds while the screen is open.
@MainActor @Observable
final class MemoryModel {
    var summary = MemorySummary.current()
    var users: [MemoryUser] = []
    var services: [BrewService]?
    var agents: [LaunchAgent] = []
    var busyService: String?
    var message: String?
    /// Apps where Quit was pressed once; the next press force quits.
    var askedToQuit: Set<String> = []

    func refreshFast() async {
        let found = await Task.detached(priority: .utility) { (MemorySummary.current(), MemoryUsers.current()) }.value
        summary = found.0
        users = found.1
    }

    func refreshSlow() async {
        services = await Task.detached(priority: .utility) { BrewServices.list() }.value
        agents = LaunchAgent.list()
    }

    func quit(_ user: MemoryUser) {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == user.key }
        guard !apps.isEmpty else {
            message = "\(user.name) isn't a regular app, so Mac Space can't quit it here."
            return
        }
        if askedToQuit.contains(user.key) {
            apps.forEach { $0.forceTerminate() }
            askedToQuit.remove(user.key)
            message = "Force quit \(user.name). Unsaved work in it is lost."
        } else {
            apps.forEach { $0.terminate() }
            askedToQuit.insert(user.key)
            message = "Asked \(user.name) to quit. If it doesn't close, press Force quit."
        }
    }

    func service(_ action: String, _ service: BrewService) async {
        busyService = service.name
        let outcome = await Task.detached(priority: .userInitiated) { BrewServices.perform(action, service.name) }.value
        busyService = nil
        message =
            outcome.ok
            ? (action == "stop"
                ? "Stopped \(service.name). It won't start at login. Start it again when a project needs it."
                : "Started \(service.name). It also starts at every login now.")
            : "brew couldn't \(action) \(service.name): \(outcome.output.suffix(200))"
        await refreshSlow()
        await refreshFast()
    }
}

struct MemoryView: View {
    @State private var memory = MemoryModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let message = memory.message {
                    NoticeBar(text: message) { memory.message = nil }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                PressureCard(summary: memory.summary)
                AppsCard(memory: memory)
                ServicesCard(memory: memory)
                LoginItemsCard(memory: memory)
            }
            .padding(20)
        }
        .task {
            await memory.refreshSlow()
            while !Task.isCancelled {
                await memory.refreshFast()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }
}

private struct PressureCard: View {
    let summary: MemorySummary

    var body: some View {
        let color: Color = summary.pressure == .normal ? .green : (summary.pressure == .warning ? .orange : .red)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(ByteFormat.memory(summary.used)) used of \(ByteFormat.memory(summary.total))")
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                Spacer()
                Label("Memory: \(summary.pressure.rawValue)", systemImage: "circle.fill")
                    .foregroundStyle(color)
            }
            ProgressView(value: Double(summary.used), total: Double(max(summary.total, 1)))
                .tint(color)
            Text(explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private var explanation: String {
        let swap =
            summary.swapUsed > 0
            ? " macOS has moved \(ByteFormat.memory(summary.swapUsed)) to the disk (swap), which slows things down."
            : ""
        switch summary.pressure {
        case .normal: return "Your Mac has enough memory right now." + swap
        case .warning, .critical: return "Your Mac is short on memory." + swap + " Quitting a big app below helps most."
        }
    }
}

private struct AppsCard: View {
    let memory: MemoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Using the most memory").font(.headline)
            Text("Each app includes its helper processes (a browser with many tabs has many).")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(memory.users) { user in
                HStack {
                    Image(systemName: user.isApp ? "app.dashed" : "gearshape").foregroundStyle(.secondary)
                    Text(user.name).lineLimit(1)
                    if user.processCount > 1 {
                        Text("\(user.processCount) processes").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(ByteFormat.memory(user.footprint)).monospacedDigit()
                        .frame(width: 80, alignment: .trailing)
                    if user.isApp && user.key != Bundle.main.bundlePath {
                        Button(memory.askedToQuit.contains(user.key) ? "Force quit" : "Quit") { memory.quit(user) }
                            .frame(width: 84)
                    } else {
                        Spacer().frame(width: 84)
                    }
                }
            }
        }
        .card()
    }
}

private struct ServicesCard: View {
    let memory: MemoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Homebrew services").font(.headline)
            Text(
                "Databases and tools that run in the background. Stop the ones you aren't using; start them when a project needs them."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            if let services = memory.services {
                if services.isEmpty {
                    Text("No Homebrew services installed.").foregroundStyle(.secondary)
                }
                ForEach(services) { service in
                    HStack {
                        Circle().fill(service.isRunning ? Color.green : .gray.opacity(0.5)).frame(width: 9, height: 9)
                        Text(service.name)
                        Text(service.isRunning ? "running" : "stopped").font(.caption).foregroundStyle(.secondary)
                        if service.startsAtLogin {
                            Text("starts at login").font(.caption).foregroundStyle(.orange)
                        }
                        Spacer()
                        if memory.busyService == service.name {
                            ProgressView().controlSize(.small)
                        } else if service.isRunning || service.startsAtLogin {
                            Button("Stop") { Task { await memory.service("stop", service) } }
                        } else {
                            Button("Start") { Task { await memory.service("start", service) } }
                        }
                    }
                }
            } else {
                Text("Homebrew isn't installed, or didn't answer.").foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private struct LoginItemsCard: View {
    let memory: MemoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Starts when you log in").font(.headline)
                Spacer()
                Button("Open Login Items settings") { NSWorkspace.shared.open(LaunchAgent.loginItemsSettingsURL) }
            }
            Text(
                "macOS doesn't let apps see or change every login item. These are the background helpers in your LaunchAgents folder; turn things off in System Settings → General → Login Items."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            ForEach(memory.agents) { agent in
                HStack {
                    Image(systemName: "bolt.horizontal.circle").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(agent.label)
                        Text(agent.program).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Button("Show in Finder", systemImage: "magnifyingglass") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: agent.path)])
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
        }
        .card()
    }
}

extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(.background.secondary))
    }
}
