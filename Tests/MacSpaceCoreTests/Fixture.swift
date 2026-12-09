import Foundation

@testable import MacSpaceCore

/// A throwaway folder that plays the role of a home folder.
final class Fixture {
    let root: String

    init() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("macspace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        root = SafetyGuard.resolve(base.path)
    }

    deinit {
        // Restore permissions so cleanup works, then remove.
        if let items = FileManager.default.enumerator(atPath: root) {
            for case let item as String in items {
                chmod(root + "/" + item, 0o755)
            }
        }
        try? FileManager.default.removeItem(atPath: root)
    }

    func path(_ relative: String) -> String { root + "/" + relative }

    @discardableResult
    func file(_ relative: String, bytes: Int) throws -> String {
        let full = path(relative)
        try FileManager.default.createDirectory(
            atPath: (full as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        // Random bytes so APFS cannot share or compress them.
        var data = Data(count: bytes)
        data.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, bytes) }
        try data.write(to: URL(fileURLWithPath: full))
        return full
    }

    func folder(_ relative: String) throws {
        try FileManager.default.createDirectory(atPath: path(relative), withIntermediateDirectories: true)
    }

    /// Size on disk, as the scanner counts it.
    static func onDisk(_ path: String) -> Int64 {
        var info = stat()
        lstat(path, &info)
        return Int64(info.st_blocks) * 512
    }
}
