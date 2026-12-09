import Foundation
import Testing

@testable import MacSpaceCore

@Suite struct SafetyTests {
    @Test func blocksSystemAndOutsidePlaces() throws {
        let fixture = try Fixture()
        let safety = SafetyGuard(home: fixture.root)
        for path in ["/System/Library", "/usr/bin/ls", "/Library/Caches", "/private/etc/hosts", "relative/path", "/"] {
            #expect(!safety.check(path).isAllowed, "\(path) should be blocked")
        }
    }

    @Test func blocksDotDotTricks() throws {
        let fixture = try Fixture()
        let safety = SafetyGuard(home: fixture.root)
        #expect(!safety.check(fixture.root + "/Library/Caches/../../../../System").isAllowed)
        #expect(!safety.check(fixture.root + "/Downloads/..").isAllowed)
    }

    @Test func blocksSymlinkedParentThatPointsOutside() throws {
        let fixture = try Fixture()
        try FileManager.default.createSymbolicLink(atPath: fixture.path("sneaky"), withDestinationPath: "/System")
        let safety = SafetyGuard(home: fixture.root)
        #expect(!safety.check(fixture.path("sneaky/Library")).isAllowed)
        // The link itself lives in home, so it may go (only the link moves).
        #expect(safety.check(fixture.path("sneaky")).isAllowed)
    }

    @Test func keepsMainFoldersButAllowsWhatIsInside() throws {
        let fixture = try Fixture()
        let safety = SafetyGuard(home: fixture.root)
        for name in ["Library", "Documents", "Downloads", "Library/Caches", "Library/Application Support", ".Trash"] {
            #expect(!safety.check(fixture.path(name)).isAllowed, "\(name) itself should stay")
        }
        #expect(safety.check(fixture.path("Library/Caches/com.spotify.client")).isAllowed)
        #expect(safety.check(fixture.path("Downloads/old.dmg")).isAllowed)
        #expect(safety.check(fixture.path("Developer/app/.next")).isAllowed)
        #expect(!safety.check(fixture.root).isAllowed)
    }

    @Test func blocksPrivateData() throws {
        let fixture = try Fixture()
        let safety = SafetyGuard(home: fixture.root)
        for path in [
            "Library/Keychains/login.keychain-db", "Library/Mobile Documents/x", "Library/Mail/V10",
            "Library/Containers/com.apple.mail/Data", "Library/Group Containers/group.com.apple.notes",
            "Pictures/Photos Library.photoslibrary/originals", ".ssh/id_ed25519", ".Trash/old.zip",
        ] {
            #expect(!safety.check(fixture.path(path)).isAllowed, "\(path) should be blocked")
        }
        // Third-party containers are fine.
        #expect(safety.check(fixture.path("Library/Containers/ru.keepcoder.Telegram/Data")).isAllowed)
    }

    @Test func blocksRunningAppsAndApplicationsFolderItself() throws {
        let fixture = try Fixture()
        let safety = SafetyGuard(home: fixture.root, protectedPaths: ["/Applications/Safari Fake.app"])
        #expect(!safety.check("/Applications/Safari Fake.app").isAllowed)
        #expect(!safety.check("/Applications/Safari Fake.app/Contents").isAllowed)
        #expect(safety.check("/Applications/Old Game.app").isAllowed)
    }

    @Test func preflightCatchesChangedOrMissingItems() throws {
        let fixture = try Fixture()
        let safety = SafetyGuard(home: fixture.root)
        let file = try fixture.file("Downloads/a.bin", bytes: 50_000)
        let size = Fixture.onDisk(file)

        #expect(safety.preflight(FileItem(path: file, size: size, modified: nil)).isAllowed)
        #expect(!safety.preflight(FileItem(path: file, size: size + 4096, modified: nil)).isAllowed)
        #expect(!safety.preflight(FileItem(path: file, size: size, modified: nil, isDirectory: true)).isAllowed)
        #expect(!safety.preflight(FileItem(path: fixture.path("Downloads/gone.bin"), size: 1, modified: nil)).isAllowed)
    }
}

@Suite struct HistoryTests {
    @Test func savesAndReloads() throws {
        let fixture = try Fixture()
        let folder = URL(fileURLWithPath: fixture.path("support"))
        let store = HistoryStore(folder: folder)
        let id = UUID()
        store.add(
            CleanupRecord(
                id: id, date: Date(),
                items: [
                    TrashedItem(originalPath: "/a", trashedPath: "/t/a", size: 10, putBack: false)
                ]))
        store.markPutBack(recordID: id, originalPath: "/a")

        let reloaded = HistoryStore(folder: folder)
        #expect(reloaded.records.count == 1)
        #expect(reloaded.records.first?.items.first?.putBack == true)
        #expect(reloaded.records.first?.totalSize == 10)
    }

    @Test func formatsSizesLikeFinder() {
        #expect(ByteFormat.string(0) == "Zero KB")
        #expect(ByteFormat.string(1_500_000_000) == "1.5 GB")
    }
}
