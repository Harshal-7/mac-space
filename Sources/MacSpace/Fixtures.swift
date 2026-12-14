#if DEBUG
    import Foundation
    import MacSpaceCore

    /// Made-up data for screenshots and tests. Nothing here reads or touches the real Mac:
    /// every path lives under /Users/demo, which doesn't exist.
    enum Fixtures {
        static let home = "/Users/demo"
        static let now = Date(timeIntervalSince1970: 1_797_206_400)  // 2026-12-14

        private static let mb = ByteFormat.megabyte
        private static let gb = ByteFormat.gigabyte

        private static func days(_ count: Double) -> Date { now.addingTimeInterval(-count * 86_400) }

        private static func folder(_ path: String, _ size: Int64, _ children: [FolderNode] = [], other: Int64 = 0)
            -> FolderNode
        {
            FolderNode(
                path: path, name: (path as NSString).lastPathComponent, isDirectory: true, size: size,
                children: children, otherSize: other, fileCount: Int(size / mb) + 1, modified: days(3))
        }

        private static func file(_ path: String, _ size: Int64, age: Double = 20) -> FolderNode {
            FolderNode(
                path: path, name: (path as NSString).lastPathComponent, isDirectory: false, size: size,
                fileCount: 1, modified: days(age))
        }

        /// A home folder with caches, projects, downloads, videos and apps.
        static func scan(date: Date = now) -> ScanResult {
            let caches = folder(
                home + "/Library/Caches", 6 * gb,
                [
                    folder(home + "/Library/Caches/com.spotify.client", 2 * gb),
                    folder(home + "/Library/Caches/Google", 1_500 * mb),
                    folder(home + "/Library/Caches/ms-playwright", 1_100 * mb),
                    folder(home + "/Library/Caches/com.apple.Safari", 900 * mb),
                ], other: 500 * mb)
            let appSupport = folder(
                home + "/Library/Application Support", 14 * gb,
                [
                    folder(
                        home + "/Library/Application Support/Claude", 9 * gb,
                        [
                            folder(home + "/Library/Application Support/Claude/vm_bundles", 8 * gb)
                        ]),
                    folder(
                        home + "/Library/Application Support/Google", 3 * gb,
                        [
                            folder(
                                home + "/Library/Application Support/Google/Chrome", 3 * gb,
                                [
                                    folder(
                                        home + "/Library/Application Support/Google/Chrome/OptGuideOnDeviceModel",
                                        2_800 * mb)
                                ])
                        ]),
                ], other: 2 * gb)
            let library = folder(home + "/Library", 22 * gb, [caches, appSupport], other: 2 * gb)
            let projects = folder(
                home + "/Developer", 12 * gb,
                [
                    folder(
                        home + "/Developer/shop", 5 * gb,
                        [
                            folder(home + "/Developer/shop/.next", 2 * gb),
                            folder(home + "/Developer/shop/node_modules", 3 * gb),
                        ]),
                    folder(home + "/Developer/blog", 3 * gb, [folder(home + "/Developer/blog/.turbo", 1 * gb)]),
                ], other: 4 * gb)
            let downloads = folder(
                home + "/Downloads", 9 * gb,
                [
                    file(home + "/Downloads/Installer-2024.dmg", 2 * gb, age: 400),
                    file(home + "/Downloads/holiday-edit.zip", 1_600 * mb, age: 300),
                    file(home + "/Downloads/slides-export.pdf", 300 * mb, age: 200),
                    file(home + "/Downloads/recent-report.zip", 700 * mb, age: 5),
                ], other: 4 * gb)
            let movies = folder(
                home + "/Movies", 18 * gb,
                [
                    file(home + "/Movies/screen-recording-march.mov", 6 * gb, age: 260),
                    file(home + "/Movies/family-trip.mp4", 4 * gb, age: 500),
                ], other: 8 * gb)
            let homeNode = folder(home, 70 * gb, [library, projects, downloads, movies], other: 9 * gb)
            let apps = folder(
                "/Applications", 24 * gb,
                [
                    FolderNode(
                        path: "/Applications/Xcode.app", name: "Xcode.app", isDirectory: true, size: 14 * gb,
                        fileCount: 9000),
                    FolderNode(
                        path: "/Applications/Final Cut Pro.app", name: "Final Cut Pro.app", isDirectory: true,
                        size: 6 * gb, fileCount: 4000),
                ], other: 4 * gb)
            let root = FolderNode(
                path: "", name: "Your folders & apps", isDirectory: true, size: 94 * gb, children: [homeNode, apps],
                fileCount: 200_000)
            let big: [FileItem] = [
                FileItem(
                    path: home + "/Library/Application Support/Claude/vm_bundles/rootfs.img", size: 8 * gb,
                    modified: days(40)),
                FileItem(path: home + "/Movies/screen-recording-march.mov", size: 6 * gb, modified: days(260)),
                FileItem(path: home + "/Movies/family-trip.mp4", size: 4 * gb, modified: days(500)),
                FileItem(path: home + "/Downloads/Installer-2024.dmg", size: 2 * gb, modified: days(400)),
                FileItem(path: home + "/Downloads/holiday-edit.zip", size: 1_600 * mb, modified: days(300)),
                FileItem(path: home + "/Developer/shop/data/export.sqlite", size: 900 * mb, modified: days(30)),
                FileItem(path: home + "/Downloads/recent-report.zip", size: 700 * mb, modified: days(5)),
                FileItem(path: home + "/Documents/Taxes/archive.zip", size: 320 * mb, modified: days(700)),
            ]
            let special: [FileItem] = [
                FileItem(path: home + "/Developer/shop/.next", size: 2 * gb, modified: days(2), isDirectory: true),
                FileItem(
                    path: home + "/Developer/shop/node_modules", size: 3 * gb, modified: days(90), isDirectory: true),
                FileItem(path: home + "/Developer/blog/.turbo", size: 1 * gb, modified: days(80), isDirectory: true),
            ]
            return ScanResult(
                root: root, bigFiles: big, specialFolders: special,
                skipped: [home + "/Library/Mail", home + "/Library/Safari"], date: date, duration: 41)
        }

        /// Builds recommendations with the real engine, with every look-up at the Mac replaced by fixed answers.
        static func recommend(_ scan: ScanResult) -> [Recommendation] {
            var engine = RecommendationEngine(
                home: home, scan: scan, installedBundleIDs: ["com.spotify.client", "com.google.Chrome"], now: now)
            engine.lastTouched = { _ in Fixtures.days(120) }
            engine.hasTool = { _ in true }
            return engine.run()
        }

        static func disk() -> DiskUsage { DiskUsage(total: 245 * gb, free: 61 * gb) }

        static func trashedItem(path: String, size: Int64) -> TrashedItem {
            decode(
                #"{"originalPath":"\#(path)","trashedPath":"\#(home)/.Trash/\#((path as NSString).lastPathComponent)","size":\#(size),"putBack":false}"#
            )
        }

        static func record(items: [TrashedItem], date: Date = Date()) -> CleanupRecord {
            let data = try! JSONEncoder().encode(items)
            let json =
                #"{"id":"\#(UUID().uuidString)","date":\#(date.timeIntervalSinceReferenceDate),"items":\#(String(data: data, encoding: .utf8)!)}"#
            return decode(json)
        }

        private static func decode<T: Decodable>(_ json: String) -> T {
            try! JSONDecoder().decode(T.self, from: Data(json.utf8))
        }

        static func history() -> [CleanupRecord] {
            [
                record(
                    items: [
                        trashedItem(path: home + "/Library/Caches/com.spotify.client", size: 2 * gb),
                        trashedItem(path: home + "/Developer/blog/.turbo", size: 1 * gb),
                    ], date: now.addingTimeInterval(-3_600)),
                record(
                    items: [
                        trashedItem(path: home + "/Downloads/old-missing-file.zip", size: 800 * mb)
                    ], date: now.addingTimeInterval(-86_400 * 1.2)),
                record(
                    items: [trashedItem(path: home + "/Library/Caches/Google", size: 1_500 * mb)],
                    date: now.addingTimeInterval(-86_400 * 9)),
            ]
        }

        /// The standard picture: a finished scan, 61 GB free, Full Disk Access on.
        static func setup(
            accent: AccentTheme = .violet, appearance: AppearanceChoice = .light
        ) -> FixtureSetup {
            let result = scan()
            var setup = FixtureSetup()
            setup.result = result
            setup.disk = disk()
            setup.history = history()
            setup.recommend = recommend
            setup.recommendations = recommend(result)
            setup.runningBundleIDs = ["com.google.Chrome"]
            setup.appNames = ["com.google.Chrome": "Google Chrome"]
            setup.protectedPaths = [home + "/Documents/Taxes"]
            setup.accent = accent
            setup.appearance = appearance
            return setup
        }

        @MainActor static func model(
            accent: AccentTheme = .violet, appearance: AppearanceChoice = .light
        ) -> AppModel {
            let model = AppModel(fixture: setup(accent: accent, appearance: appearance))
            model.screen = .overview
            return model
        }
    }

    extension MemoryFixture {
        static var standard: MemoryFixture {
            let gb = ByteFormat.gigabyte
            return MemoryFixture(
                totals: MemoryTotals(total: 8 * gb, used: 6_200_000_000, swapUsed: 2 * gb, pressure: .warning),
                apps: [
                    MemoryAppRow(
                        key: "/Applications/Google Chrome.app", name: "Google Chrome", isApp: true, footprint: 2 * gb,
                        processCount: 14),
                    MemoryAppRow(
                        key: "/Applications/Xcode.app", name: "Xcode", isApp: true, footprint: 1_400_000_000,
                        processCount: 6),
                    MemoryAppRow(key: "node", name: "node", isApp: false, footprint: 800_000_000, processCount: 3),
                ],
                services: [
                    ServiceRow(name: "mysql", isRunning: true, startsAtLogin: true),
                    ServiceRow(name: "mongodb-community", isRunning: false, startsAtLogin: false),
                ],
                helpers: [
                    LoginHelper(
                        path: "/Users/demo/Library/LaunchAgents/com.example.sync.plist", label: "com.example.sync",
                        program: "/Applications/Sync.app/Contents/MacOS/sync")
                ])
        }
    }
#endif
