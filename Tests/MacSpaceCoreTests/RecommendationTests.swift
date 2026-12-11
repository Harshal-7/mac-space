import Foundation
import Testing

@testable import MacSpaceCore

@Suite struct RecommendationTests {
    private let now = Date()
    private var longAgo: Date { now.addingTimeInterval(-200 * 86_400) }

    private func age(_ path: String, _ date: Date) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: path)
    }

    /// A pretend home folder with one example of every rule.
    private func makeHome() async throws -> (Fixture, [Recommendation]) {
        let f = try Fixture()
        try f.file("Library/Caches/com.spotify.client/data.bin", bytes: 50_000)
        try f.file("Library/Caches/com.brave.Browser/data.bin", bytes: 50_000)
        try f.file("Library/Caches/GeoServices/tiles.bin", bytes: 50_000)
        try f.file("Library/Caches/com.apple.Music/x.bin", bytes: 50_000)

        try f.file("Developer/old/package.json", bytes: 100)
        try f.file("Developer/old/node_modules/a/index.js", bytes: 50_000)
        try age(f.path("Developer/old/package.json"), longAgo)
        try f.file("Developer/new/package.json", bytes: 100)
        try f.file("Developer/new/node_modules/a/index.js", bytes: 50_000)
        try f.file("Developer/no-package/node_modules/a/index.js", bytes: 50_000)
        try f.file("Developer/app/.next/cache.bin", bytes: 50_000)
        try f.file(".bun/install/global/node_modules/x.js", bytes: 50_000)

        try f.file("Library/Application Support/com.gone.app/data.bin", bytes: 50_000)
        try f.file("Library/Application Support/com.kept.app.helper/data.bin", bytes: 50_000)
        try f.file("Library/Application Support/Google/Chrome/OptGuideOnDeviceModel/model.bin", bytes: 50_000)

        try age(f.file("Downloads/old.zip", bytes: 50_000), longAgo)
        try f.file("Downloads/new.zip", bytes: 50_000)
        try f.file("Movies/film.mp4", bytes: 300_000)

        var options = ScanOptions.standard(home: f.root)
        options.roots = [f.root]
        options.keepThreshold = 10_000
        options.bigFileMinimum = 100_000
        let scan = try await Scanner(options: options).scan()

        var engine = RecommendationEngine(
            home: f.root, scan: scan, installedBundleIDs: ["com.kept.app", "com.brave.browser"], now: now)
        engine.appNames = ["com.brave.browser": "Brave Browser"]
        engine.minimumSize = 10_000
        engine.videoMinimum = 200_000
        engine.hasTool = { _ in false }
        return (f, engine.run())
    }

    @Test func cachesAreSafeWithFriendlyNamesAndNoAppleCaches() async throws {
        let (f, recs) = try await makeHome()
        let caches = recs.filter { $0.group == .caches }
        #expect(Set(caches.map(\.title)) == ["Spotify cache", "Brave Browser cache"])
        #expect(caches.allSatisfy { $0.label == .safe })
        #expect(
            caches.first { $0.title == "Spotify cache" }?.items.first?.path
                == f.path("Library/Caches/com.spotify.client"))
    }

    @Test func onlyOldNodeModulesInRealProjects() async throws {
        let (f, recs) = try await makeHome()
        let modules = try #require(recs.first { $0.id == "old-node-modules" })
        #expect(modules.items.map(\.path) == [f.path("Developer/old/node_modules")])
        #expect(modules.label == .safe)
    }

    @Test func buildFoldersButNotHiddenToolFolders() async throws {
        let (f, recs) = try await makeHome()
        let builds = try #require(recs.first { $0.id == "build-folders" })
        #expect(builds.items.map(\.path) == [f.path("Developer/app/.next")])
        let everything = recs.flatMap(\.items).map(\.path)
        #expect(!everything.contains { $0.hasPrefix(f.path(".bun")) })
    }

    @Test func leftoversSkipInstalledAppsAndTheirHelpers() async throws {
        let (f, recs) = try await makeHome()
        let leftovers = try #require(recs.first { $0.id == "leftovers" })
        #expect(leftovers.items.map(\.path) == [f.path("Library/Application Support/com.gone.app")])
        #expect(leftovers.label == .yourCall)
    }

    @Test func personalFilesAreYourCall() async throws {
        let (f, recs) = try await makeHome()
        let downloads = try #require(recs.first { $0.id == "old-downloads" })
        #expect(downloads.items.map(\.path) == [f.path("Downloads/old.zip")])
        let videos = try #require(recs.first { $0.id == "big-videos" })
        #expect(videos.items.map(\.path) == [f.path("Movies/film.mp4")])
        let chrome = try #require(recs.first { $0.title == "Chrome's built-in AI model" })
        #expect([downloads, videos, chrome].allSatisfy { $0.label == .yourCall })
        #expect(chrome.quitFirst == ["com.google.Chrome"])
    }

    @Test func everySuggestedItemPassesTheSafetyGuard() async throws {
        let (f, recs) = try await makeHome()
        let safety = SafetyGuard(home: f.root)
        for item in recs.flatMap(\.items) {
            #expect(safety.check(item.path).isAllowed, "\(item.path)")
        }
    }

    @Test func bundleIDCheck() {
        let engine = RecommendationEngine(
            home: "/h",
            scan: ScanResult(
                root: FolderNode(path: "", name: "", isDirectory: true, size: 0), bigFiles: [],
                specialFolders: [], skipped: [], date: Date(), duration: 0),
            installedBundleIDs: ["com.google.Chrome"])
        #expect(engine.cacheName("ru.keepcoder.Telegram") == "Telegram")
        #expect(engine.cacheName("zen") == "Zen")
        #expect(engine.cacheName("com.mongodb.compass.ShipIt") == "Compass updater")
        #expect(engine.cacheName("com.spotify.client") == "Spotify")
        #expect(engine.looksLikeBundleID("com.gone.app"))
        #expect(!engine.looksLikeBundleID("Google"))
        #expect(!engine.looksLikeBundleID("com.apple.Safari"))
        #expect(engine.isInstalled("com.google.Chrome.helper"))
        #expect(engine.isInstalled("COM.GOOGLE.CHROME"))
        #expect(!engine.isInstalled("com.google.ChromeX"))
    }
}
