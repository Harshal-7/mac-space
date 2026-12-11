import Darwin
import Foundation

public struct DiskInfo: Sendable {
    public let total: Int64
    /// Free space as Finder shows it (includes space macOS can clear by itself).
    public let free: Int64
    public var used: Int64 { max(0, total - free) }

    public static func current(path: String = NSHomeDirectory()) -> DiskInfo? {
        let url = URL(fileURLWithPath: path)
        guard
            let values = try? url.resourceValues(forKeys: [
                .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
            ]),
            let total = values.volumeTotalCapacity
        else { return nil }
        let free = values.volumeAvailableCapacityForImportantUsage ?? Int64(values.volumeAvailableCapacity ?? 0)
        return DiskInfo(total: Int64(total), free: free)
    }
}

public enum FullDiskAccess {
    /// macOS gives no direct answer, so try to open files only Full Disk Access can read.
    public static func isGranted(home: String = NSHomeDirectory()) -> Bool {
        let probes = [
            home + "/Library/Application Support/com.apple.TCC/TCC.db",
            home + "/Library/Safari/Bookmarks.plist",
            home + "/Library/Containers/com.apple.stocks",
        ]
        for path in probes {
            let fd = open(path, O_RDONLY)
            if fd >= 0 {
                close(fd)
                return true
            }
        }
        return false
    }

    public static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
}

/// Keeps the last scan on disk so the app opens instantly.
public enum ScanStore {
    static var fileURL: URL { AppFolders.support.appendingPathComponent("last-scan.json") }

    public static func load() -> ScanResult? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder.iso.decode(ScanResult.self, from: data)
    }

    public static func save(_ result: ScanResult) {
        try? FileManager.default.createDirectory(at: AppFolders.support, withIntermediateDirectories: true)
        if let data = try? JSONEncoder.iso.encode(result) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
