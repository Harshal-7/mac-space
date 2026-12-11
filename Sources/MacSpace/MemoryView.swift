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
    var notice: Notice?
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
            notice = Notice("\(user.name) isn't a regular app, so Mac Space can't quit it.", .warning)
            return
        }
        if askedToQuit.contains(user.key) {
            apps.forEach { $0.forceTerminate() }
            askedToQuit.remove(user.key)
            notice = Notice("Force quit \(user.name). Any unsaved work in it is lost.", .warning)
        } else {
            apps.forEach { $0.terminate() }
            askedToQuit.insert(user.key)
            notice = Notice("Asked \(user.name) to quit. If it doesn't close, click Force Quit.")
        }
    }

    func service(_ action: String, _ service: BrewService) async {
        busyService = service.name
        let outcome = await Task.detached(priority: .userInitiated) { BrewServices.perform(action, service.name) }.value
        busyService = nil
        if outcome.ok {
            notice = Notice(
                action == "stop"
                    ? "Stopped \(service.name). It won't start at login anymore. Start it again when a project needs it."
                    : "Started \(service.name). It will also start every time you log in.",
                .success)
        } else {
            notice = Notice("Homebrew couldn't \(action) \(service.name). \(outcome.output.suffix(200))", .warning)
        }
        await refreshSlow()
        await refreshFast()
    }
}

struct MemoryView: View {
    @State private var memory = MemoryModel()

    var body: some View {
        VStack(spacing: 0) {
            if let notice = memory.notice {
                NoticeBar(text: notice.text, kind: notice.kind) { memory.notice = nil }
            }
            Page {
                PageIntro(text: Screen.memory.intro)
                PressureCard(summary: memory.summary)
                AppsCard(memory: memory)
                ServicesCard(memory: memory)
                LoginItemsCard(memory: memory)
            }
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

private struct CardTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PressureCard: View {
    let summary: MemorySummary

    var body: some View {
        let color: Color =
            summary.pressure == .normal ? Theme.safe : (summary.pressure == .warning ? Theme.yourCall : Theme.danger)
        Card {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text("\(ByteFormat.memory(summary.used)) used")
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                Text("of \(ByteFormat.memory(summary.total))").foregroundStyle(.secondary)
                Spacer()
                Badge(text: "Memory: \(summary.pressure.rawValue)", color: color, systemImage: "gauge.medium")
            }
            UsageBar(fraction: Double(summary.used) / Double(max(summary.total, 1)), color: color, height: 12)
            Text(explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var explanation: String {
        let swap =
            summary.swapUsed > 0
            ? " macOS has moved \(ByteFormat.memory(summary.swapUsed)) to the disk (called swap), which slows things down."
            : ""
        switch summary.pressure {
        case .normal: return "Your Mac has enough memory right now." + swap
        case .warning, .critical:
            return "Your Mac is short on memory." + swap + " Quitting one of the big apps below helps the most."
        }
    }
}

private struct AppsCard: View {
    let memory: MemoryModel

    var body: some View {
        Card {
            CardTitle(
                title: "Using the most memory",
                subtitle: "Each app includes its helper processes. A browser with many tabs has many of them.")
            VStack(spacing: 2) {
                ForEach(memory.users) { user in
                    HStack(spacing: Theme.Space.m) {
                        if user.isApp {
                            AppIconView(path: user.key, size: 24)
                        } else {
                            AppIconView(bundleID: nil, fallback: "gearshape.fill", size: 24)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(user.name).lineLimit(1)
                            if user.processCount > 1 {
                                Text("\(user.processCount) processes").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: Theme.Space.s)
                        UsageBar(fraction: Double(user.footprint) / Double(max(memory.summary.total, 1)))
                            .frame(width: 70)
                        SizeText(bytes: user.footprint, memory: true).frame(width: 76, alignment: .trailing)
                        Group {
                            if user.isApp && user.key != Bundle.main.bundlePath {
                                Button(memory.askedToQuit.contains(user.key) ? "Force Quit" : "Quit") {
                                    memory.quit(user)
                                }
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: 92, alignment: .trailing)
                    }
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.vertical, 5)
                    .hoverHighlight()
                }
            }
        }
    }
}

private struct ServicesCard: View {
    let memory: MemoryModel

    var body: some View {
        Card {
            CardTitle(
                title: "Homebrew services",
                subtitle:
                    "Databases and tools that run in the background. Stop the ones you aren't using, and start them again when a project needs them."
            )
            if let services = memory.services {
                if services.isEmpty {
                    Text("No Homebrew services are installed.").foregroundStyle(.secondary)
                }
                ForEach(services) { service in
                    HStack(spacing: Theme.Space.m) {
                        Circle().fill(service.isRunning ? Theme.safe : Theme.neutral).frame(width: 9, height: 9)
                        Text(service.name).fontWeight(.medium)
                        Badge(
                            text: service.isRunning ? "Running" : "Stopped",
                            color: service.isRunning ? Theme.safe : .secondary)
                        if service.startsAtLogin {
                            Badge(text: "Starts at login", color: Theme.yourCall)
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
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.vertical, 4)
                }
            } else {
                Text("Homebrew isn't installed, or it didn't answer.").foregroundStyle(.secondary)
            }
        }
    }
}

private struct LoginItemsCard: View {
    let memory: MemoryModel

    var body: some View {
        Card {
            HStack(alignment: .top) {
                CardTitle(
                    title: "Starts when you log in",
                    subtitle:
                        "Background helpers in your LaunchAgents folder. macOS doesn't let apps see or change every login item, so turn things off in System Settings → General → Login Items."
                )
                Spacer(minLength: Theme.Space.m)
                Button("Open Login Items") { NSWorkspace.shared.open(LaunchAgent.loginItemsSettingsURL) }
            }
            if memory.agents.isEmpty {
                Text("Nothing in your LaunchAgents folder.").foregroundStyle(.secondary)
            }
            VStack(spacing: 2) {
                ForEach(memory.agents) { agent in
                    HStack(spacing: Theme.Space.m) {
                        Image(systemName: "bolt.horizontal.circle.fill").foregroundStyle(.secondary).frame(width: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(agent.label).lineLimit(1)
                            Text(agent.program).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        IconButton(title: "Show in Finder", systemImage: "magnifyingglass") {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: agent.path)])
                        }
                    }
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.vertical, 5)
                    .hoverHighlight()
                }
            }
        }
    }
}
