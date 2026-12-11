import Foundation
import Testing

@testable import MacSpaceCore

@Suite struct ScannerTests {
    private func options(_ fixture: Fixture) -> ScanOptions {
        var options = ScanOptions(roots: [fixture.root])
        options.keepThreshold = 100_000
        options.bigFileMinimum = 300_000
        options.specialFolderNames = ["node_modules"]
        options.parallelDepth = 1
        return options
    }

    @Test func addsUpSizesAndKeepsBigItems() async throws {
        let fixture = try Fixture()
        let big = try fixture.file("a/big.bin", bytes: 400_000)
        let medium = try fixture.file("a/b/medium.bin", bytes: 150_000)
        let small = try fixture.file("c/small.bin", bytes: 5_000)

        let result = try await Scanner(options: options(fixture)).scan()
        let expected = Fixture.onDisk(big) + Fixture.onDisk(medium) + Fixture.onDisk(small)

        let home = try #require(result.root.children.first)
        #expect(home.size == expected)
        #expect(home.fileCount == 3)
        #expect(home.find(path: fixture.path("a"))?.size == Fixture.onDisk(big) + Fixture.onDisk(medium))
        #expect(home.find(path: fixture.path("c")) == nil)  // too small to keep on its own
        #expect(home.otherSize == Fixture.onDisk(small))
        #expect(result.bigFiles.map(\.path) == [big])
    }

    @Test func doesNotFollowSymlinksOrLoop() async throws {
        let fixture = try Fixture()
        let real = try fixture.file("real/data.bin", bytes: 200_000)
        try FileManager.default.createSymbolicLink(atPath: fixture.path("loop"), withDestinationPath: fixture.root)
        try FileManager.default.createSymbolicLink(
            atPath: fixture.path("again"), withDestinationPath: fixture.path("real"))

        let result = try await Scanner(options: options(fixture)).scan()
        #expect(result.root.children.first?.size == Fixture.onDisk(real))
    }

    @Test func countsHardLinksOnce() async throws {
        let fixture = try Fixture()
        let original = try fixture.file("one/data.bin", bytes: 200_000)
        try fixture.folder("two")
        try FileManager.default.linkItem(atPath: original, toPath: fixture.path("two/data.bin"))

        let result = try await Scanner(options: options(fixture)).scan()
        #expect(result.root.children.first?.size == Fixture.onDisk(original))
    }

    @Test func skipsUnreadableFoldersAndSaysSo() async throws {
        let fixture = try Fixture()
        try fixture.file("locked/secret.bin", bytes: 200_000)
        chmod(fixture.path("locked"), 0o000)

        let result = try await Scanner(options: options(fixture)).scan()
        #expect(result.skipped == [fixture.path("locked")])
        #expect(result.root.children.first?.size == 0)
    }

    @Test func reportsOutermostSpecialFoldersOnly() async throws {
        let fixture = try Fixture()
        try fixture.file("app/node_modules/x/index.js", bytes: 200_000)
        try fixture.file("app/node_modules/y/node_modules/z.js", bytes: 200_000)

        let result = try await Scanner(options: options(fixture)).scan()
        #expect(result.specialFolders.map(\.path) == [fixture.path("app/node_modules")])
        #expect(result.specialFolders.first?.isDirectory == true)
    }

    @Test func skipPathsAreNotEntered() async throws {
        let fixture = try Fixture()
        try fixture.file("cloud/file.bin", bytes: 200_000)
        var opts = options(fixture)
        opts.skipPaths = [fixture.path("cloud")]

        let result = try await Scanner(options: opts).scan()
        #expect(result.root.children.first?.size == 0)
    }

    @Test func removingAnItemUpdatesEveryFolderAbove() async throws {
        let fixture = try Fixture()
        let big = try fixture.file("a/b/big.bin", bytes: 400_000)
        let small = try fixture.file("a/b/small.bin", bytes: 5_000)
        var result = try await Scanner(options: options(fixture)).scan()
        let before = result.root.size

        result.itemRemoved(path: big, size: Fixture.onDisk(big))
        #expect(result.root.size == before - Fixture.onDisk(big))
        #expect(result.root.children.first?.find(path: fixture.path("a"))?.size == Fixture.onDisk(small))
        #expect(result.bigFiles.isEmpty)

        // Removing something rolled up into "other" lowers the totals too.
        let afterBig = result.root.size
        result.itemRemoved(path: small, size: Fixture.onDisk(small))
        #expect(result.root.size == afterBig - Fixture.onDisk(small))
    }

    @Test func cancelStopsTheScan() async throws {
        let fixture = try Fixture()
        try fixture.file("a/file.bin", bytes: 1_000)
        let progress = ScanProgress()
        progress.cancel()
        await #expect(throws: ScanError.self) {
            _ = try await Scanner(options: options(fixture), progress: progress).scan()
        }
    }
}
