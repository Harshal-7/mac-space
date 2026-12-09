import Darwin
import Foundation

public enum CleanLabel: String, Codable, Sendable {
    /// Comes back by itself when needed; nothing of yours is lost.
    case safe
    /// Your files or data you may want; never ticked for you.
    case yourCall
}

public enum CleanGroup: String, CaseIterable, Sendable {
    case caches = "Caches"
    case developer = "Developer"
    case appData = "Apps' data"
    case downloads = "Downloads"
    case media = "Big videos"
    case leftovers = "Leftovers from removed apps"
}

/// A clean-up that runs a tool's own command instead of moving files (e.g. `pnpm store prune`).
public struct CleanCommand: Sendable, Hashable {
    public let display: String
    /// Run through a login shell so the user's PATH (Homebrew, pnpm) is found.
    public let shellLine: String
}

/// One card on the Recommendations screen.
public struct Recommendation: Identifiable, Sendable {
    public let id: String
    public let title: String
    /// What it is, in one plain sentence.
    public let explanation: String
    /// What happens if you clear it.
    public let consequence: String
    public let label: CleanLabel
    public let group: CleanGroup
    public let items: [FileItem]
    public var command: CleanCommand?
    /// Extra advice, e.g. "Clear it inside Telegram instead".
    public var tip: String?
    /// Bundle ids of apps that must be closed first.
    public var quitFirst: [String] = []
    /// For command cards: the most it can free (the clean-up decides the real amount).
    public var estimate: Int64?
    /// The app this belongs to, for showing its icon.
    public var appBundleID: String?

    public var size: Int64 { items.reduce(0) { $0 + $1.size } }
}

/// Turns a scan into recommendations. Pure apart from `lastTouched`, so it is easy to test.
public struct RecommendationEngine {
    public let home: String
    public let scan: ScanResult
    /// Bundle ids of apps installed on this Mac (lowercased).
    public let installedBundleIDs: Set<String>
    /// App names by lowercased bundle id, for friendly cache names.
    public var appNames: [String: String] = [:]
    public let now: Date
    /// Ignore anything smaller than this.
    public var minimumSize: Int64 = 20 * ByteFormat.megabyte
    public var nodeModulesAgeDays = 60
    public var downloadsAgeDays = 90
    public var videoMinimum: Int64 = ByteFormat.gigabyte
    /// When a code project was last changed (newest date among its own files, not node_modules).
    public var lastTouched: (String) -> Date? = RecommendationEngine.projectLastTouched
    /// Whether a command-line tool exists (pnpm).
    public var hasTool: (String) -> Bool = RecommendationEngine.toolExists

    public init(home: String, scan: ScanResult, installedBundleIDs: Set<String>, now: Date = Date()) {
        self.home = home
        self.scan = scan
        self.installedBundleIDs = Set(installedBundleIDs.map { $0.lowercased() })
        self.now = now
    }

    public func run() -> [Recommendation] {
        var all: [Recommendation] = []
        all += caches()
        all += developer()
        all += appData()
        all += downloads()
        all += videos()
        all += leftovers()
        return all.filter { $0.size >= minimumSize || ($0.estimate ?? 0) >= minimumSize }
            .map { rec in
                var rec = rec
                if rec.appBundleID == nil { rec.appBundleID = rec.quitFirst.first }
                return rec
            }
            .sorted { ($0.group.order, -$0.size) < ($1.group.order, -$1.size) }
    }

    // MARK: Caches

    /// Friendly names for cache folders we know.
    static let knownCaches: [String: String] = [
        "com.spotify.client": "Spotify",
        "com.microsoft.VSCode.ShipIt": "VS Code updater",
        "com.microsoft.VSCode": "VS Code",
        "com.todesktop.230313mzl4w4u92.ShipIt": "Cursor updater",
        "Yarn": "Yarn", "pip": "pip (Python)", "pnpm": "pnpm", "Firefox": "Firefox", "Homebrew": "Homebrew",
        "Google": "Google Chrome", "BraveSoftware": "Brave", "com.anthropic.claudefordesktop": "Claude",
        "com.anthropic.claudefordesktop.ShipIt": "Claude updater", "GoogleUpdater": "Google Updater",
        "ms-playwright": "Playwright browsers", "node-gyp": "node-gyp", "bun": "Bun", "Steam": "Steam",
        "com.tinyspeck.slackmacgap": "Slack", "notion.id": "Notion", "typescript": "TypeScript",
        "Cypress": "Cypress", "go-build": "Go build cache", "JetBrains": "JetBrains IDEs",
    ]

    func caches() -> [Recommendation] {
        var result: [Recommendation] = []
        let cacheRoot = home + "/Library/Caches"
        for node in children(of: cacheRoot)
        where !node.name.hasPrefix("com.apple.") && !Self.appleCaches.contains(node.name) {
            let name = cacheName(node.name)
            var rec =
                Recommendation(
                    id: node.path, title: "\(name) cache",
                    explanation: "Temporary files \(name) keeps so it loads faster.",
                    consequence: "\(name) rebuilds what it needs as you use it. Nothing of yours is lost.",
                    label: .safe, group: .caches, items: [item(node)],
                    tip: "Best done while \(name) is closed.")
            rec.appBundleID = cacheBundleID(node.name)
            result.append(rec)
        }
        // Package manager caches outside ~/Library.
        let toolCaches: [(String, String)] = [
            (home + "/.npm/_cacache", "npm"), (home + "/.bun/install/cache", "Bun"),
            (home + "/.yarn/berry/cache", "Yarn"), (home + "/.gradle/caches", "Gradle"),
        ]
        for (path, name) in toolCaches {
            guard let node = scan.root.find(path: path) else { continue }
            result.append(
                Recommendation(
                    id: path, title: "\(name) package cache",
                    explanation: "Packages \(name) downloaded before, kept so installs are faster.",
                    consequence: "\(name) downloads them again when a project needs them.",
                    label: .safe, group: .caches, items: [item(node)]))
        }
        return result
    }

    // MARK: Developer

    /// macOS's own caches that don't start with com.apple. The system manages these.
    static let appleCaches: Set<String> = [
        "GeoServices", "SharedImageCache", "CloudKit", "FamilyCircle", "PassKit", "GameKit", "Animoji",
        "TrickPlay", "PFSceneTaxonomyData.index", "PFTimeZoneData.index", "AMSDataMigratorTool", "ARFileCache",
        "JetPackCache", "LSMImageCache", "SiriTTS", "askpermissiond", "StreamingVideoProvider", "AudioUnitCache",
        "TemporaryItems", "INSTALLATION", "MiniLauncher",
    ]

    /// "com.brave.Browser" → "Brave Browser", "com.mongodb.compass.ShipIt" → "MongoDB Compass updater".
    func cacheName(_ folder: String) -> String {
        if let known = Self.knownCaches[folder] { return known }
        let isUpdater = folder.lowercased().hasSuffix(".shipit")
        let base = isUpdater ? String(folder.dropLast(".ShipIt".count)) : folder
        let suffix = isUpdater ? " updater" : ""
        if let app = appNames[base.lowercased()] { return app + suffix }
        // Unknown ids like "ru.keepcoder.Telegram" or "zen": show the last part, capitalised.
        let last = base.split(separator: ".").last.map(String.init) ?? base
        return last.prefix(1).uppercased() + last.dropFirst() + suffix
    }

    /// Cache folders whose name isn't the app's bundle id.
    static let cacheApps: [String: String] = [
        "Google": "com.google.Chrome", "BraveSoftware": "com.brave.Browser", "Firefox": "org.mozilla.firefox",
        "Steam": "com.valvesoftware.steam", "zen": "app.zen-browser.zen",
    ]

    func cacheBundleID(_ folder: String) -> String? {
        if let known = Self.cacheApps[folder] { return known }
        guard folder.split(separator: ".").count >= 3 else { return nil }
        return folder.hasSuffix(".ShipIt") ? String(folder.dropLast(".ShipIt".count)) : folder
    }

    static let buildFolderNames: Set<String> = [".next", ".turbo", ".nuxt", ".svelte-kit", ".parcel-cache"]

    func developer() -> [Recommendation] {
        var result: [Recommendation] = []
        let codeFolders = scan.specialFolders.filter { isInUserProject($0.path) }

        let builds = codeFolders.filter { Self.buildFolderNames.contains($0.name) && $0.size >= minimumSize }
        if !builds.isEmpty {
            result.append(
                Recommendation(
                    id: "build-folders", title: "Build folders in code projects",
                    explanation: "Folders like .next and .turbo that your dev server and builds create.",
                    consequence:
                        "They're rebuilt the next time you run the project. The first start is a little slower.",
                    label: .safe, group: .developer, items: builds))
        }

        let cutoff = now.addingTimeInterval(-Double(nodeModulesAgeDays) * 86_400)
        let oldModules = codeFolders.filter { folder in
            guard folder.name == "node_modules", folder.size >= minimumSize else { return false }
            let project = (folder.path as NSString).deletingLastPathComponent
            guard FileManager.default.fileExists(atPath: project + "/package.json") else { return false }
            guard let touched = lastTouched(project) else { return false }
            return touched < cutoff
        }
        if !oldModules.isEmpty {
            result.append(
                Recommendation(
                    id: "old-node-modules",
                    title: "Packages in projects you haven't touched for \(nodeModulesAgeDays) days",
                    explanation:
                        "The node_modules folders of code projects you haven't changed in \(nodeModulesAgeDays) days.",
                    consequence: "Run npm install (or pnpm, yarn or bun install) in a project to get them back.",
                    label: .safe, group: .developer, items: oldModules))
        }

        let xcodeBits = [
            home + "/Library/Developer/Xcode/DerivedData", home + "/Library/Developer/CoreSimulator/Caches",
        ].compactMap { scan.root.find(path: $0) }
        for node in xcodeBits {
            result.append(
                Recommendation(
                    id: node.path, title: node.name == "DerivedData" ? "Xcode build files" : "Simulator caches",
                    explanation: "Leftovers from building apps in Xcode.",
                    consequence: "Xcode creates them again on the next build.",
                    label: .safe, group: .developer, items: [item(node)]))
        }

        if let store = scan.root.find(path: home + "/Library/pnpm/store"), hasTool("pnpm") {
            var prune = Recommendation(
                id: "pnpm-prune", title: "Unused packages in the pnpm store",
                explanation: "pnpm keeps one shared copy of every package. Some aren't used by any project anymore.",
                consequence:
                    "Runs pnpm's own clean-up command. It doesn't use the Trash, but it only removes packages no project uses. The size shown is the whole store; the real saving is usually smaller.",
                label: .safe, group: .developer, items: [])
            prune.command = CleanCommand(display: "pnpm store prune", shellLine: "pnpm store prune")
            prune.estimate = store.size
            result.append(prune)
        }
        return result
    }

    // MARK: Apps' data

    func appData() -> [Recommendation] {
        var result: [Recommendation] = []
        let support = home + "/Library/Application Support"

        if let node = scan.root.find(path: support + "/Google/Chrome/OptGuideOnDeviceModel") {
            var rec = Recommendation(
                id: node.path, title: "Chrome's built-in AI model",
                explanation: "A model Chrome downloads for on-device AI features, like help with writing.",
                consequence: "Chrome downloads it again unless you turn the feature off.",
                label: .yourCall, group: .appData, items: [item(node)])
            rec.tip = "To stop it coming back, open Chrome → Settings → System and turn off On-device AI."
            rec.quitFirst = ["com.google.Chrome"]
            result.append(rec)
        }
        if let node = scan.root.find(path: support + "/Claude/vm_bundles") {
            var rec = Recommendation(
                id: node.path, title: "Claude's Cowork virtual machine",
                explanation: "The small virtual computer Claude Desktop uses for Cowork tasks.",
                consequence: "It downloads again (several GB) the next time you use Cowork.",
                label: .yourCall, group: .appData, items: [item(node)])
            rec.tip = "Keep it if you use Cowork."
            rec.quitFirst = ["com.anthropic.claudefordesktop"]
            result.append(rec)
        }

        let groups = home + "/Library/Group Containers"
        for container in children(of: groups) where container.name.hasSuffix("ru.keepcoder.Telegram") {
            let media = descendants(of: container) { $0.name == "media" && $0.path.contains("/postbox/") }
            if !media.isEmpty {
                var rec = Recommendation(
                    id: container.path + "#media", title: "Telegram downloaded media",
                    explanation: "Photos, videos and files from your chats that Telegram saved on this Mac.",
                    consequence: "They stay in your chats and download again when you open them.",
                    label: .yourCall, group: .appData, items: media.map(item))
                rec.tip = "You can also clear this inside Telegram: Settings → Data and Storage → Storage Usage."
                rec.quitFirst = ["ru.keepcoder.Telegram"]
                result.append(rec)
            }
        }
        if let media = scan.root.find(path: groups + "/group.net.whatsapp.WhatsApp.shared/Message/Media") {
            var rec = Recommendation(
                id: media.path, title: "WhatsApp media",
                explanation: "Photos, videos and voice notes from your WhatsApp chats, saved on this Mac.",
                consequence: "Media that isn't saved anywhere else will be gone from this Mac.",
                label: .yourCall, group: .appData, items: [item(media)])
            rec.tip = "Safer to clear inside WhatsApp: Settings → Storage, then choose which chats to clear."
            rec.quitFirst = ["net.whatsapp.WhatsApp"]
            result.append(rec)
        }

        let docker: [(String, String, String)] = [
            (groups + "/HUAQ24HBR6.dev.orbstack/data", "OrbStack (Docker) data", "dev.kdrag0n.MacVirt"),
            (home + "/Library/Containers/com.docker.docker/Data", "Docker Desktop data", "com.docker.docker"),
        ]
        for (path, title, bundle) in docker {
            guard let node = scan.root.find(path: path) else { continue }
            var rec = Recommendation(
                id: path, title: title,
                explanation: "Your containers, images and volumes.",
                consequence: "All containers, images and their data are deleted.",
                label: .yourCall, group: .appData, items: [item(node)])
            rec.tip = "Only clear this if you no longer use Docker."
            rec.quitFirst = [bundle]
            result.append(rec)
        }
        return result
    }

    // MARK: Downloads, videos

    func downloads() -> [Recommendation] {
        let cutoff = now.addingTimeInterval(-Double(downloadsAgeDays) * 86_400)
        let old = children(of: home + "/Downloads").filter { ($0.modified ?? now) < cutoff }
        guard !old.isEmpty else { return [] }
        return [
            Recommendation(
                id: "old-downloads", title: "Downloads older than \(downloadsAgeDays) days",
                explanation: "Big files in your Downloads folder that haven't changed in \(downloadsAgeDays) days.",
                consequence: "These are your files. Check each one before you tick it.",
                label: .yourCall, group: .downloads, items: old.map(item))
        ]
    }

    static let videoExtensions: Set<String> = ["mp4", "mov", "mkv", "avi", "m4v", "webm", "wmv"]

    func videos() -> [Recommendation] {
        let downloadsFolder = home + "/Downloads/"
        let big = scan.bigFiles.filter {
            $0.size >= videoMinimum
                && Self.videoExtensions.contains(($0.path as NSString).pathExtension.lowercased())
                && !$0.path.hasPrefix(home + "/Library/")
                && !$0.path.hasPrefix(downloadsFolder)  // already in the Downloads card
        }
        guard !big.isEmpty else { return [] }
        return [
            Recommendation(
                id: "big-videos", title: "Videos over \(ByteFormat.string(videoMinimum))",
                explanation: "Movies and screen recordings stored on this Mac.",
                consequence: "These are your files. Move the ones you want to keep to an external drive first.",
                label: .yourCall, group: .media, items: big)
        ]
    }

    // MARK: Leftovers

    func leftovers() -> [Recommendation] {
        // Caches of removed apps already show up as cache cards, so only these two places.
        let places = [home + "/Library/Application Support", home + "/Library/Containers"]
        var items: [FileItem] = []
        for place in places {
            for node in children(of: place) where looksLikeBundleID(node.name) && !isInstalled(node.name) {
                items.append(item(node))
            }
        }
        guard !items.isEmpty else { return [] }
        return [
            Recommendation(
                id: "leftovers", title: "Data from apps you've deleted",
                explanation:
                    "Settings and files left behind by apps that are no longer installed. They're named by the app's ID, like com.company.app.",
                consequence: "If you install the app again, it starts fresh.",
                label: .yourCall, group: .leftovers, items: items.sorted { $0.size > $1.size })
        ]
    }

    func looksLikeBundleID(_ name: String) -> Bool {
        let lower = name.lowercased()
        guard !lower.hasPrefix("com.apple."), lower.split(separator: ".").count >= 3 else { return false }
        return lower.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" }
    }

    /// Matches helpers and updaters too: "com.google.chrome.helper" belongs to "com.google.chrome",
    /// and "com.microsoft.vscode.shipit" to "com.microsoft.vscode".
    func isInstalled(_ name: String) -> Bool {
        let lower = name.lowercased()
        return installedBundleIDs.contains { id in
            lower == id || lower.hasPrefix(id + ".") || id.hasPrefix(lower + ".")
        }
    }

    // MARK: Helpers

    private func item(_ node: FolderNode) -> FileItem {
        FileItem(path: node.path, size: node.size, modified: node.modified, isDirectory: node.isDirectory)
    }

    private func children(of path: String) -> [FolderNode] {
        scan.root.find(path: path)?.children.filter { $0.size >= minimumSize } ?? []
    }

    private func descendants(of node: FolderNode, where match: (FolderNode) -> Bool) -> [FolderNode] {
        var found: [FolderNode] = []
        for child in node.children where child.isDirectory {
            if match(child) { found.append(child) } else { found += descendants(of: child, where: match) }
        }
        return found
    }

    /// Code projects live in normal folders, not in ~/Library or hidden tool folders like ~/.bun.
    func isInUserProject(_ path: String) -> Bool {
        guard path.hasPrefix(home + "/") else { return false }
        let first = path.dropFirst(home.count + 1).split(separator: "/").first.map(String.init) ?? ""
        return first != "Library" && !first.hasPrefix(".")
    }

    public static func projectLastTouched(_ project: String) -> Date? {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: project) else { return nil }
        var newest: Date?
        for name in names where name != "node_modules" && !Self.buildFolderNames.contains(name) && name != ".DS_Store" {
            var info = stat()
            guard lstat(project + "/" + name, &info) == 0 else { continue }
            let date = Scanner.date(info.st_mtimespec)
            if newest == nil || date > newest! { newest = date }
        }
        return newest
    }

    public static func toolExists(_ name: String) -> Bool {
        ShellRunner.run("command -v \(name)").status == 0
    }
}

extension CleanGroup {
    var order: Int { CleanGroup.allCases.firstIndex(of: self) ?? 0 }
}

/// Bundle ids of apps in the usual app folders.
public enum InstalledApps {
    public static func bundleIDs(home: String = NSHomeDirectory()) -> Set<String> {
        Set(names(home: home).keys)
    }

    /// App names by lowercased bundle id.
    public static func names(home: String = NSHomeDirectory()) -> [String: String] {
        var ids: [String: String] = [:]
        for folder in ["/Applications", home + "/Applications", "/System/Applications", "/Applications/Utilities"] {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { continue }
            for name in names where name.hasSuffix(".app") {
                if let id = Bundle(path: folder + "/" + name)?.bundleIdentifier {
                    ids[id.lowercased()] = (name as NSString).deletingPathExtension
                }
            }
        }
        return ids
    }
}

/// Runs a line in the user's login shell (so Homebrew and pnpm are on PATH) and returns its output.
public enum ShellRunner {
    public static func run(_ line: String) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", line]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
