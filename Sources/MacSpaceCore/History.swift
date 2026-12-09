import Foundation

public struct TrashedItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String { originalPath }
    public let originalPath: String
    public let trashedPath: String
    public let size: Int64
    public var putBack: Bool
}

/// One press of "Move to Trash".
public struct CleanupRecord: Codable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public var items: [TrashedItem]

    public var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
}

/// Saves the clean-up history as JSON in Application Support.
public final class HistoryStore: @unchecked Sendable {
    private let fileURL: URL
    public private(set) var records: [CleanupRecord] = []

    public init(folder: URL = AppFolders.support) {
        fileURL = folder.appendingPathComponent("history.json")
        if let data = try? Data(contentsOf: fileURL),
            let saved = try? JSONDecoder.iso.decode([CleanupRecord].self, from: data)
        {
            records = saved
        }
    }

    public func add(_ record: CleanupRecord) {
        records.insert(record, at: 0)
        save()
    }

    public func markPutBack(recordID: UUID, originalPath: String) {
        guard let r = records.firstIndex(where: { $0.id == recordID }),
            let i = records[r].items.firstIndex(where: { $0.originalPath == originalPath })
        else { return }
        records[r].items[i].putBack = true
        save()
    }

    private func save() {
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder.iso.encode(records) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

public enum AppFolders {
    public static var support: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacSpace", isDirectory: true)
    }
}

extension JSONEncoder {
    static var iso: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var iso: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
