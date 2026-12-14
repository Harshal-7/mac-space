import AppKit
import MacSpaceCore
import SwiftUI

// MARK: - Rows the screen shows (built from MacSpaceCore's types, or from fixtures)

struct MemoryTotals: Equatable {
    var total: Int64
    var used: Int64
    var swapUsed: Int64
    var pressure: MemorySummary.Pressure

    init(total: Int64, used: Int64, swapUsed: Int64, pressure: MemorySummary.Pressure) {
        self.total = total
        self.used = used
        self.swapUsed = swapUsed
        self.pressure = pressure
    }

    init(_ summary: MemorySummary) {
        self.init(
            total: summary.total, used: summary.used, swapUsed: summary.swapUsed, pressure: summary.pressure)
    }
}

struct MemoryAppRow: Identifiable, Hashable {
    /// The .app bundle path, or the process name for things that aren't apps.
    let key: String
    let name: String
    let isApp: Bool
    let footprint: Int64
    let processCount: Int
    var id: String { key }

    init(key: String, name: String, isApp: Bool, footprint: Int64, processCount: Int) {
        self.key = key
        self.name = name
        self.isApp = isApp
        self.footprint = footprint
        self.processCount = processCount
    }

    init(_ user: MemoryUser) {
        self.init(
            key: user.key, name: user.name, isApp: user.isApp, footprint: user.footprint,
            processCount: user.processCount)
    }
}

struct ServiceRow: Identifiable, Hashable {
    let name: String
    var isRunning: Bool
    var startsAtLogin: Bool
    var id: String { name }

    init(name: String, isRunning: Bool, startsAtLogin: Bool) {
        self.name = name
        self.isRunning = isRunning
        self.startsAtLogin = startsAtLogin
    }

    init(_ service: BrewService) {
        self.init(name: service.name, isRunning: service.isRunning, startsAtLogin: service.startsAtLogin)
    }
}

struct LoginHelper: Identifiable, Hashable {
    let path: String
    let label: String
    let program: String
    var id: String { path }

    init(path: String, label: String, program: String) {
        self.path = path
        self.label = label
        self.program = program
    }

    init(_ agent: LaunchAgent) {
        self.init(path: agent.path, label: agent.label, program: agent.program)
    }
}

#if DEBUG
    /// Made-up memory numbers for screenshots and tests.
    struct MemoryFixture {
        var totals: MemoryTotals
        var apps: [MemoryAppRow]
        /// nil plays "Homebrew isn't installed".
        var services: [ServiceRow]?
        var helpers: [LoginHelper]
    }
#endif

enum MemoryTab: String, CaseIterable, Identifiable {
    case apps = "Apps"
    case services = "Services"
    case loginItems = "Login Items"

    var id: String { rawValue }

    var caption: String {
        switch self {
        case .apps: return "Each app includes its helper processes. A browser with many tabs has many."
        case .services: return "Stopping a Homebrew service also keeps it from starting at login."
        case .loginItems: return "Helpers in your LaunchAgents folder that start when you log in."
        }
    }
}

// MARK: - Model

/// Live memory numbers. Refreshes every 3 seconds while the screen is open.
@MainActor @Observable
final class MemoryModel {
    var totals: MemoryTotals
    var users: [MemoryAppRow] = []
    var services: [ServiceRow]?
    var agents: [LoginHelper] = []
    var busyService: String?
    var notice: Notice?
    var tab: MemoryTab = .apps
    /// Apps where Quit was pressed once; the next press force quits.
    var askedToQuit: Set<String> = []
    let isFixture: Bool
    /// What a fixture run "did" instead of really doing it (checked by tests).
    private(set) var fixtureLog: [String] = []

    init() {
        totals = MemoryTotals(MemorySummary.current())
        isFixture = false
    }

    #if DEBUG
        init(fixture: MemoryFixture) {
            totals = fixture.totals
            users = fixture.apps
            services = fixture.services
            agents = fixture.helpers
            isFixture = true
        }
    #endif

    func refreshFast() async {
        guard !isFixture else { return }
        let found = await Task.detached(priority: .utility) { (MemorySummary.current(), MemoryUsers.current()) }.value
        totals = MemoryTotals(found.0)
        users = found.1.map(MemoryAppRow.init)
    }

    func refreshSlow() async {
        guard !isFixture else { return }
        services = await Task.detached(priority: .utility) { BrewServices.list() }.value?.map(ServiceRow.init)
        agents = LaunchAgent.list().map(LoginHelper.init)
    }

    /// The first call asks the app to quit politely; the second force quits it.
    func quit(_ user: MemoryAppRow) {
        let force = askedToQuit.contains(user.key)
        if isFixture {
            fixtureLog.append((force ? "force-quit:" : "quit:") + user.name)
        } else {
            let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == user.key }
            guard !apps.isEmpty else {
                notice = Notice("\(user.name) isn't a regular app, so Mac Space can't quit it.", .warning)
                return
            }
            if force { apps.forEach { $0.forceTerminate() } } else { apps.forEach { $0.terminate() } }
        }
        if force {
            askedToQuit.remove(user.key)
            if isFixture { users.removeAll { $0.key == user.key } }
            notice = Notice("Force quit \(user.name). Any unsaved work in it is lost.", .warning)
        } else {
            askedToQuit.insert(user.key)
            notice = Notice("Asked \(user.name) to quit. If it doesn't close, click Force Quit.")
        }
    }

    func service(_ action: String, _ service: ServiceRow) async {
        busyService = service.name
        let ok: Bool
        var output = ""
        if isFixture {
            fixtureLog.append("\(action):\(service.name)")
            if let index = services?.firstIndex(where: { $0.name == service.name }) {
                services?[index].isRunning = action == "start"
                services?[index].startsAtLogin = action == "start"
            }
            ok = true
        } else {
            let name = service.name
            let outcome = await Task.detached(priority: .userInitiated) { BrewServices.perform(action, name) }.value
            ok = outcome.ok
            output = outcome.output
        }
        busyService = nil
        if ok {
            notice = Notice(
                action == "stop"
                    ? "Stopped \(service.name). It won't start at login anymore. Start it again when a project needs it."
                    : "Started \(service.name). It will also start every time you log in.",
                .success)
        } else {
            notice = Notice("Homebrew couldn't \(action) \(service.name). \(output.suffix(200))", .warning)
        }
        await refreshSlow()
        await refreshFast()
    }
}

// MARK: - Screen

struct MemoryView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingQuit: MemoryAppRow?
    @State private var openedHelper: LoginHelper?

    var body: some View {
        let memory = model.memory
        @Bindable var memoryBindable = memory
        VStack(spacing: 0) {
            if let notice = memory.notice {
                NoticeBar(text: notice.text, kind: notice.kind) { memory.notice = nil }
            }
            Page {
                PageHeading("Memory", "See how apps and background services share your RAM.")
                Surface {
                    MemoryBreakdown(totals: memory.totals, appBytes: memory.users.reduce(0) { $0 + $1.footprint })
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 16) {
                        Picker("Show", selection: $memoryBindable.tab) {
                            ForEach(MemoryTab.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 290)
                        Spacer(minLength: 0)
                        if memory.tab == .loginItems {
                            Button("Open Login Items") { model.openLoginItemsSettings() }
                                .buttonStyle(QuietStyle())
                                .help("Opens System Settings → General → Login Items")
                        } else {
                            Text(memory.tab.caption)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                                .lineLimit(1...2)
                        }
                    }
                    Surface {
                        VStack(alignment: .leading, spacing: 0) {
                            switch memory.tab {
                            case .apps: appRows(memory)
                            case .services: serviceRows(memory)
                            case .loginItems: loginRows(memory)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if memory.tab == .loginItems {
                        Text(
                            "macOS doesn't let apps see or change every login item. Turn the rest off in System Settings → General → Login Items."
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1...3)
                    }
                }
            }
        }
        .task {
            guard !memory.isFixture else { return }
            await memory.refreshSlow()
            while !Task.isCancelled {
                await memory.refreshFast()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .alert(item: $pendingQuit) { app in
            let force = memory.askedToQuit.contains(app.key)
            return Alert(
                title: Text(force ? "Force Quit \(app.name)?" : "Quit \(app.name)?"),
                message: Text(
                    force
                        ? "\(app.name) stops right away. Anything you haven't saved in it is lost."
                        : "Mac Space asks \(app.name) to close. If it has unsaved work, it will ask you first."),
                primaryButton: force
                    ? .destructive(Text("Force Quit")) { memory.quit(app) }
                    : .default(Text("Quit")) { memory.quit(app) },
                secondaryButton: .cancel())
        }
        .sheet(item: $openedHelper) { helper in
            LoginHelperSheet(helper: helper) { openedHelper = nil }
        }
    }

    // MARK: Apps

    @ViewBuilder private func appRows(_ memory: MemoryModel) -> some View {
        if memory.users.isEmpty {
            EmptyRows(symbol: "memorychip", title: "Reading memory use…", detail: "This takes a few seconds.")
        } else {
            let biggest = Double(memory.users.map(\.footprint).max() ?? 1)
            ForEach(memory.users) { user in
                if user.id != memory.users.first?.id { Divider() }
                HStack(spacing: 12) {
                    if user.isApp && !model.isFixture {
                        AppIconView(path: user.key, fallback: "app.fill", size: 31)
                    } else {
                        ActivityMark(symbol: user.isApp ? "app.fill" : "gearshape.fill")
                    }
                    RowName(
                        name: user.name,
                        detail: user.processCount == 1 ? "1 process" : "\(user.processCount) processes")
                    Spacer(minLength: 8)
                    UsageBar(fraction: Double(user.footprint) / max(biggest, 1)).frame(width: 95)
                    SizeText(bytes: user.footprint, memory: true).frame(width: 72, alignment: .trailing)
                    Group {
                        if user.isApp && user.key != Bundle.main.bundlePath {
                            Button(memory.askedToQuit.contains(user.key) ? "Force Quit" : "Quit") {
                                pendingQuit = user
                            }
                            .buttonStyle(QuietStyle())
                            .help(
                                memory.askedToQuit.contains(user.key)
                                    ? "Stop \(user.name) right away. Unsaved work is lost."
                                    : "Ask \(user.name) to quit"
                            )
                            .accessibilityLabel(
                                (memory.askedToQuit.contains(user.key) ? "Force quit " : "Quit ") + user.name)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: 96, alignment: .trailing)
                }
                .padding(.vertical, 9)
            }
        }
    }

    // MARK: Services

    @ViewBuilder private func serviceRows(_ memory: MemoryModel) -> some View {
        if let services = memory.services {
            if services.isEmpty {
                EmptyRows(
                    symbol: "server.rack", title: "No Homebrew services",
                    detail: "Databases and tools you run with Homebrew show up here.")
            }
            ForEach(services) { service in
                if service.id != services.first?.id { Divider() }
                HStack(spacing: 12) {
                    ActivityMark(symbol: "server.rack")
                    RowName(
                        name: service.name,
                        detail: service.startsAtLogin ? "Starts at login" : "Homebrew service")
                    Spacer(minLength: 8)
                    HStack(spacing: 6) {
                        Circle().fill(service.isRunning ? Theme.safe : Theme.muted).frame(width: 7, height: 7)
                        Text(service.isRunning ? "Running" : "Stopped").font(.callout).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    Group {
                        if memory.busyService == service.name {
                            ProgressView().controlSize(.small)
                        } else if service.isRunning || service.startsAtLogin {
                            Button("Stop") { Task { await memory.service("stop", service) } }
                                .buttonStyle(QuietStyle())
                                .accessibilityLabel("Stop \(service.name)")
                        } else {
                            Button("Start") { Task { await memory.service("start", service) } }
                                .buttonStyle(QuietStyle())
                                .accessibilityLabel("Start \(service.name)")
                        }
                    }
                    .frame(width: 72, alignment: .trailing)
                }
                .padding(.vertical, 11)
            }
        } else {
            EmptyRows(
                symbol: "shippingbox", title: "Homebrew isn't installed",
                detail: "Or it didn't answer. Services started with Homebrew show up here.")
        }
    }

    // MARK: Login items

    @ViewBuilder private func loginRows(_ memory: MemoryModel) -> some View {
        if memory.agents.isEmpty {
            EmptyRows(
                symbol: "bolt.horizontal", title: "Nothing in your LaunchAgents folder",
                detail: "Other login items are listed in System Settings.")
        }
        ForEach(memory.agents) { agent in
            if agent.id != memory.agents.first?.id { Divider() }
            HStack(spacing: 12) {
                ActivityMark(symbol: "bolt.fill")
                RowName(name: agent.label, detail: agent.program.isEmpty ? model.shortPath(agent.path) : agent.program)
                Spacer(minLength: 8)
                IconButton(title: "Show \(agent.label) in Finder", systemImage: "magnifyingglass") {
                    model.showInFinder(agent.path)
                }
                Button("Details") { openedHelper = agent }
                    .buttonStyle(QuietStyle())
                    .accessibilityLabel("Details for \(agent.label)")
            }
            .padding(.vertical, 11)
        }
    }
}

extension AppModel {
    func openLoginItemsSettings() {
        guard !isFixture else { return }
        NSWorkspace.shared.open(LaunchAgent.loginItemsSettingsURL)
    }
}

// MARK: - Pieces

private struct RowName: View {
    let name: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .help(detail)
    }
}

private struct EmptyRows: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(1...3)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .accessibilityElement(children: .combine)
    }
}

private struct MemoryBreakdown: View {
    @Environment(\.appAccent) private var accent
    let totals: MemoryTotals
    /// What the apps in the list add up to.
    let appBytes: Int64

    var body: some View {
        let used = min(max(totals.used, 0), totals.total)
        let apps = min(appBytes, used)
        let color: Color =
            totals.pressure == .normal ? Theme.safe : (totals.pressure == .warning ? Theme.yourCall : Theme.danger)
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(ByteFormat.memory(used)) used")
                        .font(.system(size: 23, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("of \(ByteFormat.memory(totals.total))").foregroundStyle(.secondary)
                }
                Spacer()
                Label(
                    totals.pressure == .normal ? "Normal pressure" : "Memory: \(totals.pressure.rawValue)",
                    systemImage: totals.pressure == .normal ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .font(.callout.weight(.medium))
                .foregroundStyle(color)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(color.opacity(0.1), in: Capsule())
            }
            Ribbon(
                parts: [
                    RibbonPart(title: "Apps", bytes: apps, color: accent),
                    RibbonPart(title: "System & other", bytes: used - apps, color: Theme.otherSlice),
                    RibbonPart(
                        title: "Available", bytes: totals.total - used,
                        color: Color.primary.opacity(0.14)),
                ], memory: true, height: 12)
            Text(explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1...3)
        }
    }

    private var explanation: String {
        let swap =
            totals.swapUsed > 0
            ? " macOS has moved \(ByteFormat.memory(totals.swapUsed)) to the disk (called swap), which slows things down."
            : ""
        switch totals.pressure {
        case .normal: return "Your Mac has enough memory right now." + swap
        case .warning, .critical:
            return "Your Mac is short on memory." + swap + " Quitting one of the big apps below helps the most."
        }
    }
}

private struct LoginHelperSheet: View {
    @Environment(AppModel.self) private var model
    let helper: LoginHelper
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ActivityMark(symbol: "bolt.fill")
                VStack(alignment: .leading, spacing: 3) {
                    Text(helper.label).font(.headline).lineLimit(2)
                    Text("Starts when you log in").font(.callout).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Program").font(.callout.weight(.medium))
                Text(helper.program.isEmpty ? "Not listed" : helper.program)
                    .font(.callout).textSelection(.enabled).lineLimit(1...4)
                Text("File").font(.callout.weight(.medium)).padding(.top, 4)
                Text(model.shortPath(helper.path)).font(.callout).textSelection(.enabled).lineLimit(1...3)
            }
            Text(
                "Mac Space only lists helpers. To turn one off, use System Settings → General → Login Items, or remove its file from the LaunchAgents folder."
            )
            .foregroundStyle(.secondary)
            .lineLimit(1...5)
            HStack {
                Button("Show in Finder") { model.showInFinder(helper.path) }.buttonStyle(QuietStyle())
                Button("Open Login Items") { model.openLoginItemsSettings() }.buttonStyle(QuietStyle())
                Spacer()
                Button("Done", action: done).buttonStyle(PrimaryStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 460)
    }
}
