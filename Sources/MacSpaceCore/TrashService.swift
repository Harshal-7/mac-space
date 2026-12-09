import Foundation

public struct TrashOutcome: Sendable {
    public let item: FileItem
    /// nil when it moved; otherwise the reason it was skipped.
    public let problem: String?
}

/// Moves items to Finder's Trash (never deletes) and records them so they can be put back.
public final class TrashService: @unchecked Sendable {
    public var safety: SafetyGuard
    private let history: HistoryStore
    private let fileManager = FileManager.default

    public init(safety: SafetyGuard, history: HistoryStore) {
        self.safety = safety
        self.history = history
    }

    public func moveToTrash(_ items: [FileItem]) -> [TrashOutcome] {
        var outcomes: [TrashOutcome] = []
        var moved: [TrashedItem] = []
        for item in items {
            let verdict = safety.preflight(item)
            if case .blocked(let reason) = verdict {
                outcomes.append(TrashOutcome(item: item, problem: reason))
                continue
            }
            do {
                var resulting: NSURL?
                try fileManager.trashItem(at: URL(fileURLWithPath: item.path), resultingItemURL: &resulting)
                moved.append(
                    TrashedItem(
                        originalPath: item.path, trashedPath: resulting?.path ?? "", size: item.size, putBack: false))
                outcomes.append(TrashOutcome(item: item, problem: nil))
            } catch {
                outcomes.append(TrashOutcome(item: item, problem: error.localizedDescription))
            }
        }
        if !moved.isEmpty {
            history.add(CleanupRecord(id: UUID(), date: Date(), items: moved))
        }
        return outcomes
    }

    /// Moves an item from the Trash back to where it was.
    public func putBack(_ item: TrashedItem, recordID: UUID) throws {
        guard !item.trashedPath.isEmpty, fileManager.fileExists(atPath: item.trashedPath) else {
            throw PutBackError.notInTrash
        }
        guard !fileManager.fileExists(atPath: item.originalPath) else {
            throw PutBackError.somethingIsThere
        }
        let folder = (item.originalPath as NSString).deletingLastPathComponent
        try fileManager.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try fileManager.moveItem(atPath: item.trashedPath, toPath: item.originalPath)
        history.markPutBack(recordID: recordID, originalPath: item.originalPath)
    }
}

public enum PutBackError: LocalizedError {
    case notInTrash
    case somethingIsThere

    public var errorDescription: String? {
        switch self {
        case .notInTrash: return "It is no longer in the Trash (the Trash may have been emptied)."
        case .somethingIsThere: return "Something with the same name is already in that place."
        }
    }
}
