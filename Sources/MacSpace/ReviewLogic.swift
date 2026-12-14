import Foundation
import MacSpaceCore

// Small, pure pieces of logic the screens use. Kept apart from the views so tests can check them.

/// Total and free space on the disk.
struct DiskUsage: Equatable {
    let total: Int64
    let free: Int64
    var used: Int64 { max(0, total - free) }

    init(total: Int64, free: Int64) {
        self.total = total
        self.free = free
    }

    static func current() -> DiskUsage? {
        DiskInfo.current().map { DiskUsage(total: $0.total, free: $0.free) }
    }
}

/// How the disk splits into parts that never overlap: your scanned folders and apps, everything else macOS keeps,
/// the Trash and free space. The four parts always add up to the size of the disk.
struct StorageBreakdown: Equatable {
    let folders: Int64
    let other: Int64
    let trash: Int64
    let free: Int64
    /// What the scan counted (folders and apps plus the Trash inside the home folder), capped at what is used.
    let scanned: Int64

    init(disk: DiskUsage, scanned: Int64, trash: Int64) {
        let used = max(0, disk.used)
        // The Trash sits inside the scanned home folder, so it is taken out of "folders" instead of added on top.
        let counted = min(max(0, scanned), used)
        let trashPart = min(max(0, trash), counted)
        self.scanned = counted
        self.trash = trashPart
        self.folders = counted - trashPart
        self.other = used - counted
        self.free = max(0, min(disk.free, disk.total))
    }

    var total: Int64 { folders + other + trash + free }
}

/// The sizes you can pick for Big Files, in megabytes.
enum BigFileLimits {
    static let megabytes = [100, 250, 500, 1000, 5000, 10000, 50000]

    static func label(_ mb: Int) -> String { mb >= 1000 ? "\(mb / 1000) GB" : "\(mb) MB" }
}

enum BigFileSort: String, CaseIterable {
    case name = "Name"
    case size = "Size"
    case date = "Last changed"
}

enum BigFileFilter {
    /// Files at least `limitMB` big whose name or folder contains the search text, in the chosen order.
    static func apply(
        _ files: [FileItem], limitMB: Int, query: String, sort: BigFileSort, ascending: Bool
    ) -> [FileItem] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let minimum = Int64(limitMB) * ByteFormat.megabyte
        let visible = files.filter {
            $0.size >= minimum
                && (term.isEmpty || $0.name.localizedCaseInsensitiveContains(term)
                    || $0.folder.localizedCaseInsensitiveContains(term))
        }
        return visible.sorted { lhs, rhs in
            let (a, b) = ascending ? (lhs, rhs) : (rhs, lhs)
            switch sort {
            case .name:
                let order = a.name.localizedStandardCompare(b.name)
                return order == .orderedSame ? a.id < b.id : order == .orderedAscending
            case .size: return a.size == b.size ? a.id < b.id : a.size < b.size
            case .date: return a.changed == b.changed ? a.id < b.id : a.changed < b.changed
            }
        }
    }
}

extension FileItem {
    /// Sortable date (sorting needs a non-optional value).
    var changed: Date { modified ?? .distantPast }
}

/// One item moved to the Trash, with the press of "Move to Trash" it belongs to.
struct HistoryEntry: Identifiable {
    let record: CleanupRecord
    let item: TrashedItem
    var id: String { record.id.uuidString + "|" + item.originalPath }
}

/// The items moved on one day.
struct HistoryDay: Identifiable {
    let day: Date
    let entries: [HistoryEntry]
    var id: Date { day }
    var total: Int64 { entries.reduce(0) { $0 + $1.item.size } }
}

enum HistoryGrouping {
    /// Newest day first, and within a day newest press first.
    static func days(_ records: [CleanupRecord], calendar: Calendar = .current) -> [HistoryDay] {
        let sorted = records.sorted { $0.date > $1.date }
        var order: [Date] = []
        var byDay: [Date: [HistoryEntry]] = [:]
        for record in sorted {
            let day = calendar.startOfDay(for: record.date)
            if byDay[day] == nil { order.append(day) }
            byDay[day, default: []].append(contentsOf: record.items.map { HistoryEntry(record: record, item: $0) })
        }
        return order.map { HistoryDay(day: $0, entries: byDay[$0] ?? []) }
    }

    /// "Today", "Yesterday" or the date.
    static func title(_ day: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(day, inSameDayAs: yesterday)
        {
            return "Yesterday"
        }
        return day.formatted(date: .long, time: .omitted)
    }
}

/// A Clean Up row's state, worked out once so the row, the section total and the footer agree.
struct CleanUpRowState {
    /// Paths that can be ticked right now.
    let tickable: [String]
    /// The app that has to be closed first, if one is open.
    let quitFirst: String?
    var isLocked: Bool { tickable.isEmpty }
}
