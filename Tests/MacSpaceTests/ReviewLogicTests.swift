import Foundation
import Testing

@testable import MacSpace
@testable import MacSpaceCore

private let gb = ByteFormat.gigabyte
private let mb = ByteFormat.megabyte

@Suite struct StorageBreakdownTests {
    @Test func partsAddUpToTheDisk() {
        let disk = DiskUsage(total: 245 * gb, free: 61 * gb)
        let split = StorageBreakdown(disk: disk, scanned: 94 * gb, trash: 4 * gb)
        #expect(split.total == disk.total)
        #expect(split.trash == 4 * gb)
        #expect(split.folders == 90 * gb)  // Trash is taken out of the folders, never added twice
        #expect(split.other == 90 * gb)
    }

    @Test func scanBiggerThanUsedIsCapped() {
        let disk = DiskUsage(total: 100 * gb, free: 50 * gb)
        let split = StorageBreakdown(disk: disk, scanned: 80 * gb, trash: 0)
        #expect(split.other == 0)
        #expect(split.folders == 50 * gb)
        #expect(split.total == disk.total)
    }

    @Test func trashBiggerThanScanIsCapped() {
        let disk = DiskUsage(total: 100 * gb, free: 50 * gb)
        let split = StorageBreakdown(disk: disk, scanned: 10 * gb, trash: 20 * gb)
        #expect(split.trash == 10 * gb)
        #expect(split.folders == 0)
        #expect(split.total == disk.total)
    }

    @Test func negativeInputsDoNotBreakIt() {
        let split = StorageBreakdown(disk: DiskUsage(total: 10, free: 20), scanned: -5, trash: -1)
        #expect(split.folders >= 0 && split.other >= 0 && split.trash >= 0)
    }
}

@Suite struct BigFileFilterTests {
    let files = [
        FileItem(path: "/Users/demo/Movies/a.mov", size: 6 * gb, modified: Date(timeIntervalSince1970: 300)),
        FileItem(path: "/Users/demo/Downloads/b.zip", size: 700 * mb, modified: Date(timeIntervalSince1970: 100)),
        FileItem(path: "/Users/demo/Downloads/c.dmg", size: 2 * gb, modified: nil),
    ]

    @Test func limitHidesSmallFiles() {
        let shown = BigFileFilter.apply(files, limitMB: 1000, query: "", sort: .size, ascending: false)
        #expect(shown.map(\.name) == ["a.mov", "c.dmg"])
    }

    @Test func searchMatchesNameAndFolder() {
        #expect(BigFileFilter.apply(files, limitMB: 100, query: "ZIP", sort: .size, ascending: false).count == 1)
        #expect(BigFileFilter.apply(files, limitMB: 100, query: "downloads", sort: .name, ascending: true).count == 2)
        #expect(BigFileFilter.apply(files, limitMB: 100, query: "nothing", sort: .size, ascending: false).isEmpty)
    }

    @Test func sortsByEachColumnBothWays() {
        func names(_ sort: BigFileSort, _ up: Bool) -> [String] {
            BigFileFilter.apply(files, limitMB: 100, query: "", sort: sort, ascending: up).map(\.name)
        }
        #expect(names(.name, true) == ["a.mov", "b.zip", "c.dmg"])
        #expect(names(.name, false) == ["c.dmg", "b.zip", "a.mov"])
        #expect(names(.size, false) == ["a.mov", "c.dmg", "b.zip"])
        #expect(names(.date, false) == ["a.mov", "b.zip", "c.dmg"])  // no date counts as oldest
    }
}

@Suite struct HistoryGroupingTests {
    @Test @MainActor func groupsByDayNewestFirst() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Fixtures.now
        let records = [
            Fixtures.record(
                items: [Fixtures.trashedItem(path: "/Users/demo/old", size: 1)],
                date: now.addingTimeInterval(-86_400 * 5)),
            Fixtures.record(items: [Fixtures.trashedItem(path: "/Users/demo/a", size: 2)], date: now),
            Fixtures.record(items: [Fixtures.trashedItem(path: "/Users/demo/b", size: 3)], date: now),
        ]
        let days = HistoryGrouping.days(records, calendar: calendar)
        #expect(days.count == 2)
        #expect(days[0].entries.count == 2)
        #expect(days[0].total == 5)
        #expect(HistoryGrouping.title(days[0].day, now: now, calendar: calendar) == "Today")
        #expect(HistoryGrouping.title(days[1].day, now: now, calendar: calendar) != "Today")
    }

    @Test func emptyHistoryHasNoDays() {
        #expect(HistoryGrouping.days([]).isEmpty)
    }
}
