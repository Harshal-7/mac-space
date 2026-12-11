import Darwin
import Foundation

public enum SafetyVerdict: Equatable, Sendable {
    case allowed
    case blocked(String)

    public var isAllowed: Bool { self == .allowed }
}

/// Decides whether an item may go to the Trash. Checked again right before every move.
public struct SafetyGuard: Sendable {
    public let home: String
    /// Only items strictly inside these folders can be moved.
    public let allowedRoots: [String]
    /// Extra items that must never move, with everything inside them (running apps, this app).
    public var protectedPaths: Set<String>

    public init(
        home: String = NSHomeDirectory(), extraRoots: [String] = ["/Applications"], protectedPaths: Set<String> = []
    ) {
        let realHome = Self.resolve(home)
        self.home = realHome
        self.allowedRoots = [realHome] + extraRoots.map(Self.resolve)
        self.protectedPaths = Set(protectedPaths.map(Self.resolve))
    }

    /// Folders that hold your stuff. Things inside them can go; the folders themselves stay.
    var keptFolders: Set<String> {
        let names = [
            "Library", "Documents", "Desktop", "Downloads", "Pictures", "Movies", "Music", "Public",
            "Applications", "Developer", ".Trash", ".config", ".local",
            "Library/Caches", "Library/Application Support", "Library/Containers", "Library/Group Containers",
            "Library/Preferences", "Library/LaunchAgents", "Library/Logs", "Library/Developer",
        ]
        return Set(names.map { home + "/" + $0 })
    }

    /// Never touch these or anything inside them.
    var blockedTrees: [String] {
        [
            "Library/Keychains", "Library/Mobile Documents", "Library/CloudStorage", "Library/Mail",
            "Library/Messages", "Library/Accounts", "Library/Calendars", "Library/Safari",
            "Library/Application Support/AddressBook", "Library/Application Support/com.apple.TCC",
            "Library/Containers/com.apple.", "Library/Group Containers/group.com.apple.",
            "Pictures/Photos Library.photoslibrary", ".Trash/", ".ssh", ".gnupg",
        ].map { home + "/" + $0 }
    }

    public func check(_ path: String) -> SafetyVerdict {
        guard path.hasPrefix("/") else { return .blocked("Not a full path.") }
        let real = Self.resolve(path)

        guard allowedRoots.contains(where: { real.hasPrefix($0 + "/") }) else {
            return .blocked("Outside your home folder and Applications. Mac Space never touches system files.")
        }
        if keptFolders.contains(real) {
            return .blocked(
                "This is one of your main folders. Mac Space can clear things inside it, not the folder itself.")
        }
        for tree in blockedTrees {
            // "com.apple." and ".Trash/" match by name start; the others are whole folders.
            let prefix = tree.hasSuffix("/") || tree.hasSuffix(".") ? tree : tree + "/"
            if real == tree || real.hasPrefix(prefix) {
                return .blocked("Protected: this holds passwords, mail, photos, iCloud files or Apple's own app data.")
            }
        }
        for item in protectedPaths where real == item || real.hasPrefix(item + "/") {
            return .blocked("This app is open, or it's Mac Space itself. Quit it first.")
        }
        if allowedRoots.dropFirst().contains(real) {
            return .blocked("This is a main folder of your Mac.")
        }
        return .allowed
    }

    /// The full check run right before a move: allowed place, still there, unchanged.
    public func preflight(_ item: FileItem) -> SafetyVerdict {
        let verdict = check(item.path)
        guard verdict.isAllowed else { return verdict }
        var info = stat()
        guard lstat(item.path, &info) == 0 else {
            return .blocked("It's not there anymore.")
        }
        let isDirectory = (info.st_mode & S_IFMT) == S_IFDIR
        if isDirectory != item.isDirectory {
            return .blocked("It changed since the last scan. Scan again first.")
        }
        if !isDirectory && (info.st_mode & S_IFMT) == S_IFREG {
            let size = Int64(info.st_blocks) * 512
            if size != item.size {
                return .blocked("Its size changed since the last scan. Scan again first.")
            }
        }
        return .allowed
    }

    /// Cleans up the path and follows symlinks in the folders above it (not the item itself,
    /// so trashing a symlink only trashes the link).
    static func resolve(_ path: String) -> String {
        let clean = (path as NSString).standardizingPath
        let parent = (clean as NSString).deletingLastPathComponent
        let last = (clean as NSString).lastPathComponent
        if parent.isEmpty || parent == clean { return realPath(clean) }
        let realParent = realPath(parent)
        return realParent == "/" ? "/" + last : realParent + "/" + last
    }

    private static func realPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
