import Darwin
import Foundation

public struct MemorySummary: Sendable {
    public let total: Int64
    /// Memory in use by apps, wired memory and compressed memory (like Activity Monitor's "Memory Used").
    public let used: Int64
    public let swapUsed: Int64
    public let pressure: Pressure

    public enum Pressure: String, Sendable {
        case normal = "Normal"
        case warning = "Getting tight"
        case critical = "Very tight"
    }

    public static func current() -> MemorySummary {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        var used: Int64 = 0
        if kr == KERN_SUCCESS {
            let page = Int64(vm_kernel_page_size)
            let appPages = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
            used = (appPages + Int64(stats.wire_count) + Int64(stats.compressor_page_count)) * page
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)

        var level: Int32 = 1
        var levelSize = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0)
        let pressure: Pressure = level >= 4 ? .critical : (level == 2 ? .warning : .normal)

        return MemorySummary(total: total, used: min(used, total), swapUsed: Int64(swap.xsu_used), pressure: pressure)
    }
}

/// An app (with all its helper processes) or a lone process, and the memory it uses.
public struct MemoryUser: Identifiable, Sendable, Hashable {
    public var id: String { key }
    /// The .app bundle path, or the process name for things that aren't apps.
    public let key: String
    public let name: String
    public let isApp: Bool
    public let footprint: Int64
    public let processCount: Int
}

public enum MemoryUsers {
    /// Your processes grouped by app, biggest first. Uses the same "memory footprint" number as Activity Monitor.
    public static func current(limit: Int = 15) -> [MemoryUser] {
        var samples: [(path: String, footprint: Int64)] = []
        for pid in allPIDs() {
            guard let footprint = footprint(pid), footprint > 0, let path = executablePath(pid) else { continue }
            samples.append((path, footprint))
        }
        return group(samples).prefix(limit).map { $0 }
    }

    /// Pure part, tested: "…/Google Chrome.app/Contents/Frameworks/…/Google Chrome Helper" counts as Google Chrome.
    static func group(_ samples: [(path: String, footprint: Int64)]) -> [MemoryUser] {
        var totals: [String: (name: String, isApp: Bool, bytes: Int64, count: Int)] = [:]
        for sample in samples {
            let (key, name, isApp) = owner(of: sample.path)
            var entry = totals[key] ?? (name, isApp, 0, 0)
            entry.bytes += sample.footprint
            entry.count += 1
            totals[key] = entry
        }
        return totals.map { key, value in
            MemoryUser(
                key: key, name: value.name, isApp: value.isApp, footprint: value.bytes, processCount: value.count)
        }
        .sorted { $0.footprint > $1.footprint }
    }

    static func owner(of path: String) -> (key: String, name: String, isApp: Bool) {
        if let range = path.range(of: ".app/") {
            let bundle = String(path[..<range.lowerBound]) + ".app"
            let name = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            return (bundle, name, true)
        }
        let name = (path as NSString).lastPathComponent
        return (name, name, false)
    }

    private static func allPIDs() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(0, filled)))).filter { $0 > 0 }
    }

    private static func footprint(_ pid: pid_t) -> Int64? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return result == 0 ? Int64(info.ri_phys_footprint) : nil
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(cString: buffer) : nil
    }
}

/// A Homebrew background service such as MySQL or MongoDB.
public struct BrewService: Identifiable, Sendable, Hashable, Decodable {
    public var id: String { name }
    public let name: String
    public let status: String
    /// The launch agent file; present when the service starts at login.
    public let file: String?

    public var isRunning: Bool { status == "started" || status == "scheduled" }
    /// Registered to start at login (brew services start).
    public var startsAtLogin: Bool { file.map { $0.contains("/LaunchAgents/") } ?? false && status != "none" }
}

public enum BrewServices {
    /// Homebrew may print notices ("Downloading API data") before the JSON, so start at the first "[".
    public static func parse(_ output: String) -> [BrewService] {
        guard let start = output.firstIndex(of: "[") else { return [] }
        return (try? JSONDecoder().decode([BrewService].self, from: Data(output[start...].utf8))) ?? []
    }

    public static func list() -> [BrewService]? {
        let run = ShellRunner.run("HOMEBREW_NO_AUTO_UPDATE=1 brew services list --json")
        guard run.status == 0 else { return nil }
        return parse(run.output)
    }

    /// action: "start" (now and at every login), "stop" (now and not at login).
    @discardableResult
    public static func perform(_ action: String, _ name: String) -> (ok: Bool, output: String) {
        guard ["start", "stop"].contains(action), name.allSatisfy({ $0.isLetter || $0.isNumber || "-_@.".contains($0) })
        else { return (false, "Not allowed.") }
        let run = ShellRunner.run("HOMEBREW_NO_AUTO_UPDATE=1 brew services \(action) \(name)")
        return (run.status == 0, run.output)
    }
}

/// Things in ~/Library/LaunchAgents that start when you log in.
public struct LaunchAgent: Identifiable, Sendable, Hashable {
    public var id: String { path }
    public let path: String
    public let label: String
    public let program: String

    public static func list(home: String = NSHomeDirectory()) -> [LaunchAgent] {
        let folder = home + "/Library/LaunchAgents"
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return [] }
        return names.filter { $0.hasSuffix(".plist") }.sorted().compactMap { name in
            let path = folder + "/" + name
            guard let plist = NSDictionary(contentsOfFile: path) else { return nil }
            let label = plist["Label"] as? String ?? (name as NSString).deletingPathExtension
            let program = (plist["Program"] as? String) ?? ((plist["ProgramArguments"] as? [String])?.first ?? "")
            return LaunchAgent(path: path, label: label, program: program)
        }
    }

    public static let loginItemsSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!
}
