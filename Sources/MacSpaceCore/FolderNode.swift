import Foundation

/// One folder (or big file) in the scan tree.
/// Small items are not kept one by one; their total lives in `otherSize`, so the tree stays small in memory.
public final class FolderNode: Codable, Identifiable, @unchecked Sendable {
    public var id: String { path }
    public let path: String
    public let name: String
    public let isDirectory: Bool
    public internal(set) var size: Int64
    /// Kept children, biggest first.
    public internal(set) var children: [FolderNode]
    /// Total size of children too small to keep one by one.
    public internal(set) var otherSize: Int64
    public internal(set) var fileCount: Int
    public let modified: Date?

    public init(
        path: String, name: String, isDirectory: Bool, size: Int64,
        children: [FolderNode] = [], otherSize: Int64 = 0, fileCount: Int = 0, modified: Date? = nil
    ) {
        self.path = path
        self.name = name
        self.isDirectory = isDirectory
        self.size = size
        self.children = children.sorted { $0.size > $1.size }
        self.otherSize = otherSize
        self.fileCount = fileCount
        self.modified = modified
    }

    /// Finds the node at `path`, if it is kept in the tree.
    public func find(path target: String) -> FolderNode? {
        if path == target { return self }
        for child in children where child.isDirectory && target.hasPrefix(child.path + "/") {
            return child.find(path: target)
        }
        return children.first { $0.path == target }
    }

    /// Takes an item that was moved to the Trash out of the tree and subtracts its size
    /// from every folder above it. Works for items that were rolled up into `otherSize` too.
    /// Returns false if the path is not under this node.
    @discardableResult
    public func removeItem(path target: String, size removedSize: Int64) -> Bool {
        guard target.hasPrefix(path + "/") || (path == "/" && target.hasPrefix("/")) else { return false }
        if let index = children.firstIndex(where: { $0.path == target }) {
            let removed = children.remove(at: index)
            size = max(0, size - removed.size)
            fileCount = max(0, fileCount - removed.fileCount - (removed.isDirectory ? 0 : 1))
            return true
        }
        for child in children where child.isDirectory {
            if child.removeItem(path: target, size: removedSize) {
                size = max(0, size - removedSize)
                children.sort { $0.size > $1.size }
                return true
            }
        }
        // Not kept one by one: it was part of the small items.
        let taken = min(otherSize, removedSize)
        otherSize -= taken
        size = max(0, size - taken)
        return true
    }
}

/// A file or folder found by the scan (big files, special folders like node_modules).
public struct FileItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let size: Int64
    public let modified: Date?
    public let isDirectory: Bool

    public init(path: String, size: Int64, modified: Date?, isDirectory: Bool = false) {
        self.path = path
        self.size = size
        self.modified = modified
        self.isDirectory = isDirectory
    }

    public var name: String { (path as NSString).lastPathComponent }
    public var folder: String { (path as NSString).deletingLastPathComponent }
}

public struct ScanResult: Codable, Sendable {
    /// A made-up top node whose children are the scanned roots (Home, Applications).
    public let root: FolderNode
    /// Every file at or above `bigFileMinimum`, biggest first.
    public internal(set) var bigFiles: [FileItem]
    /// Folders whose name is in `specialFolderNames` (node_modules, .next, ...), outermost only.
    public internal(set) var specialFolders: [FileItem]
    /// Folders the app could not read.
    public let skipped: [String]
    public let date: Date
    public let duration: TimeInterval

    public init(
        root: FolderNode, bigFiles: [FileItem], specialFolders: [FileItem], skipped: [String],
        date: Date, duration: TimeInterval
    ) {
        self.root = root
        self.bigFiles = bigFiles
        self.specialFolders = specialFolders
        self.skipped = skipped
        self.date = date
        self.duration = duration
    }

    /// Call after an item went to the Trash, so every screen shows the new sizes.
    public mutating func itemRemoved(path: String, size: Int64) {
        for scanned in root.children where path.hasPrefix(scanned.path + "/") {
            if scanned.removeItem(path: path, size: size) {
                root.size = max(0, root.size - size)
            }
        }
        bigFiles.removeAll { $0.path == path || $0.path.hasPrefix(path + "/") }
        specialFolders.removeAll { $0.path == path || $0.path.hasPrefix(path + "/") }
    }
}
