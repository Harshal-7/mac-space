import Darwin
import Foundation

public struct ScanOptions: Sendable {
    /// Folders to scan, e.g. the home folder and /Applications.
    public var roots: [String]
    /// Folders and files smaller than this are rolled up into "other" to keep memory low.
    public var keepThreshold: Int64 = 20 * ByteFormat.megabyte
    /// Files at or above this size are listed in `bigFiles`, so the Big files screen can
    /// change its limit (down to this) without a new scan.
    public var bigFileMinimum: Int64 = 100 * ByteFormat.megabyte
    /// Folder paths never entered.
    public var skipPaths: Set<String> = []
    /// Folder names reported in `specialFolders` (outermost match only).
    public var specialFolderNames: Set<String> = []
    /// Folders read at the same time.
    public var maxParallel: Int = 4
    /// Below this depth (counted from each root) folders are scanned in parallel.
    public var parallelDepth: Int = 3

    public init(roots: [String]) {
        self.roots = roots
    }

    /// The default for this Mac: home folder + /Applications, skipping cloud folders
    /// so the scan never makes iCloud or Google Drive download files.
    public static func standard(home: String = NSHomeDirectory()) -> ScanOptions {
        var options = ScanOptions(roots: [home, "/Applications"])
        options.skipPaths = [
            home + "/Library/CloudStorage",
            home + "/Library/Mobile Documents",
        ]
        options.specialFolderNames = ["node_modules", ".next", ".turbo", ".nuxt", ".svelte-kit", ".parcel-cache"]
        return options
    }
}

/// Live numbers the screen shows while a scan runs. Safe to read from any thread.
public final class ScanProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var _files = 0
    private var _bytes: Int64 = 0
    private var _currentPath = ""
    private var _cancelled = false

    public init() {}

    public var snapshot: (files: Int, bytes: Int64, currentPath: String) {
        lock.lock()
        defer { lock.unlock() }
        return (_files, _bytes, _currentPath)
    }

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _cancelled
    }

    public func cancel() {
        lock.lock()
        _cancelled = true
        lock.unlock()
    }

    func add(files: Int, bytes: Int64, path: String) {
        lock.lock()
        _files += files
        _bytes += bytes
        _currentPath = path
        lock.unlock()
    }
}

public enum ScanError: Error {
    case cancelled
}

/// Walks folders with plain POSIX calls (readdir + fstatat): fast, never opens files,
/// never follows symlinks, never leaves the disk it started on.
public final class Scanner: @unchecked Sendable {
    // macOS marks cloud placeholders (iCloud, Drive) with this flag; reading them would download them.
    static let datalessFlag: UInt32 = 0x4000_0000

    private let options: ScanOptions
    private let progress: ScanProgress
    private let limiter: AsyncLimiter
    private let lock = NSLock()
    private var bigFiles: [FileItem] = []
    private var specialFolders: [FileItem] = []
    private var skipped: [String] = []
    private var seenHardLinks: Set<HardLinkID> = []

    private struct HardLinkID: Hashable {
        let device: dev_t
        let inode: ino_t
    }

    private struct Entry {
        let name: String
        let info: stat
    }

    public init(options: ScanOptions, progress: ScanProgress = ScanProgress()) {
        self.options = options
        self.progress = progress
        self.limiter = AsyncLimiter(limit: max(1, options.maxParallel))
    }

    public func scan() async throws -> ScanResult {
        let started = Date()
        var rootNodes: [FolderNode] = []
        for root in options.roots {
            var info = stat()
            guard lstat(root, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { continue }
            let node = await scanFolder(
                path: root, name: (root as NSString).lastPathComponent, device: info.st_dev,
                depth: 0, insideSpecial: false, modified: Self.date(info.st_mtimespec))
            rootNodes.append(node)
        }
        if progress.isCancelled { throw ScanError.cancelled }

        let total = rootNodes.reduce(Int64(0)) { $0 + $1.size }
        let files = rootNodes.reduce(0) { $0 + $1.fileCount }
        let root = FolderNode(
            path: "", name: "Scanned", isDirectory: true, size: total, children: rootNodes, fileCount: files)
        return makeResult(root: root, started: started)
    }

    private func makeResult(root: FolderNode, started: Date) -> ScanResult {
        lock.lock()
        defer { lock.unlock() }
        return ScanResult(
            root: root,
            bigFiles: bigFiles.sorted { $0.size > $1.size },
            specialFolders: specialFolders.sorted { $0.size > $1.size },
            skipped: skipped.sorted(),
            date: Date(),
            duration: Date().timeIntervalSince(started))
    }

    // MARK: - Walking

    private func scanFolder(
        path: String, name: String, device: dev_t, depth: Int, insideSpecial: Bool, modified: Date?
    ) async -> FolderNode {
        if depth >= options.parallelDepth {
            await limiter.acquire()
            defer { limiter.release() }
            return scanFolderSync(
                path: path, name: name, device: device, insideSpecial: insideSpecial, modified: modified)
        }

        await limiter.acquire()
        let entries = readEntries(path)
        limiter.release()

        var tally = Tally()
        var folders: [(String, String, Date?, Bool)] = []
        for entry in entries ?? [] {
            let childPath = Self.join(path, entry.name)
            if let folder = classify(entry, childPath: childPath, device: device, tally: &tally) {
                folders.append((childPath, entry.name, folder, isSpecial(entry.name, insideSpecial)))
            }
        }

        let children = await withTaskGroup(of: (FolderNode, Bool).self) { group in
            for (childPath, childName, childModified, special) in folders {
                group.addTask {
                    let node = await self.scanFolder(
                        path: childPath, name: childName, device: device, depth: depth + 1,
                        insideSpecial: insideSpecial || special, modified: childModified)
                    return (node, special)
                }
            }
            var nodes: [(FolderNode, Bool)] = []
            for await result in group { nodes.append(result) }
            return nodes
        }
        for (node, special) in children {
            tally.addFolder(node, keep: options.keepThreshold)
            if special && !insideSpecial { recordSpecial(node) }
        }
        return tally.node(path: path, name: name, modified: modified)
    }

    private func scanFolderSync(
        path: String, name: String, device: dev_t, insideSpecial: Bool, modified: Date?
    ) -> FolderNode {
        var tally = Tally()
        guard !progress.isCancelled, let entries = readEntries(path) else {
            return tally.node(path: path, name: name, modified: modified)
        }
        for entry in entries {
            let childPath = Self.join(path, entry.name)
            guard let childModified = classify(entry, childPath: childPath, device: device, tally: &tally) else {
                continue
            }
            let special = isSpecial(entry.name, insideSpecial)
            let node = scanFolderSync(
                path: childPath, name: entry.name, device: device,
                insideSpecial: insideSpecial || special, modified: childModified)
            tally.addFolder(node, keep: options.keepThreshold)
            if special && !insideSpecial { recordSpecial(node) }
        }
        return tally.node(path: path, name: name, modified: modified)
    }

    /// Counts a file into the tally. For a folder that should be entered, returns its date
    /// (wrapped in an optional-of-optional so "enter, date unknown" differs from "skip").
    private func classify(_ entry: Entry, childPath: String, device: dev_t, tally: inout Tally) -> Date?? {
        let info = entry.info
        switch info.st_mode & S_IFMT {
        case S_IFDIR:
            guard info.st_dev == device,  // another disk or volume
                !options.skipPaths.contains(childPath),
                (info.st_flags & Self.datalessFlag) == 0  // cloud placeholder folder
            else { return nil }
            return .some(Self.date(info.st_mtimespec))
        case S_IFREG:
            var size = Int64(info.st_blocks) * 512  // size on disk, like Finder
            if info.st_nlink > 1 && !firstTimeSeen(device: info.st_dev, inode: info.st_ino) {
                size = 0  // hard link to a file already counted
            }
            let fileModified = Self.date(info.st_mtimespec)
            tally.addFile(
                path: childPath, name: entry.name, size: size, modified: fileModified,
                keep: options.keepThreshold)
            if size >= options.bigFileMinimum {
                lock.lock()
                bigFiles.append(FileItem(path: childPath, size: size, modified: fileModified))
                lock.unlock()
            }
            return nil
        default:
            return nil  // symlinks, sockets, devices: tiny, and never followed
        }
    }

    private func readEntries(_ path: String) -> [Entry]? {
        guard let dir = opendir(path) else {
            if errno == EACCES || errno == EPERM {
                lock.lock()
                if skipped.count < 500 { skipped.append(path) }
                lock.unlock()
            }
            return nil
        }
        defer { closedir(dir) }
        let fd = dirfd(dir)
        var entries: [Entry] = []
        var files = 0
        var bytes: Int64 = 0
        while let raw = readdir(dir) {
            let name = withUnsafePointer(to: &raw.pointee.d_name) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: Int(raw.pointee.d_namlen) + 1) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." { continue }
            var info = stat()
            guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            if (info.st_mode & S_IFMT) == S_IFREG {
                files += 1
                bytes += Int64(info.st_blocks) * 512
            }
            entries.append(Entry(name: name, info: info))
        }
        progress.add(files: files, bytes: bytes, path: path)
        return entries
    }

    private func isSpecial(_ name: String, _ insideSpecial: Bool) -> Bool {
        !insideSpecial && options.specialFolderNames.contains(name)
    }

    private func recordSpecial(_ node: FolderNode) {
        lock.lock()
        specialFolders.append(FileItem(path: node.path, size: node.size, modified: node.modified, isDirectory: true))
        lock.unlock()
    }

    private func firstTimeSeen(device: dev_t, inode: ino_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return seenHardLinks.insert(HardLinkID(device: device, inode: inode)).inserted
    }

    static func join(_ folder: String, _ name: String) -> String {
        folder == "/" ? "/" + name : folder + "/" + name
    }

    static func date(_ time: timespec) -> Date {
        Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1e9)
    }
}

/// Adds up one folder's contents while it is being read.
private struct Tally {
    var size: Int64 = 0
    var otherSize: Int64 = 0
    var fileCount = 0
    var kept: [FolderNode] = []

    mutating func addFile(path: String, name: String, size fileSize: Int64, modified: Date?, keep: Int64) {
        size += fileSize
        fileCount += 1
        if fileSize >= keep {
            kept.append(FolderNode(path: path, name: name, isDirectory: false, size: fileSize, modified: modified))
        } else {
            otherSize += fileSize
        }
    }

    mutating func addFolder(_ node: FolderNode, keep: Int64) {
        size += node.size
        fileCount += node.fileCount
        if node.size >= keep {
            kept.append(node)
        } else {
            otherSize += node.size
        }
    }

    func node(path: String, name: String, modified: Date?) -> FolderNode {
        FolderNode(
            path: path, name: name, isDirectory: true, size: size, children: kept,
            otherSize: otherSize, fileCount: fileCount, modified: modified)
    }
}

/// Lets at most `limit` folder reads run at once, so an 8 GB Mac stays responsive.
final class AsyncLimiter: @unchecked Sendable {
    private let lock = NSLock()
    private var available: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) {
        available = limit
    }

    func acquire() async {
        if tryTake() { return }
        await withCheckedContinuation { continuation in enqueue(continuation) }
    }

    private func tryTake() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard available > 0 else { return false }
        available -= 1
        return true
    }

    private func enqueue(_ continuation: CheckedContinuation<Void, Never>) {
        lock.lock()
        if available > 0 {  // a permit came back meanwhile
            available -= 1
            lock.unlock()
            continuation.resume()
        } else {
            waiters.append(continuation)
            lock.unlock()
        }
    }

    func release() {
        lock.lock()
        if waiters.isEmpty {
            available += 1
            lock.unlock()
        } else {
            let next = waiters.removeFirst()
            lock.unlock()
            next.resume()  // the permit passes straight to the next waiter
        }
    }
}
