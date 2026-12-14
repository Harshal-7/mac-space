import Foundation
import Testing

@testable import MacSpace
@testable import MacSpaceCore

/// These run on made-up data under /Users/demo. Nothing on the real disk is read, moved or restored.
@Suite @MainActor struct AppModelFixtureTests {
    @Test func selectionStartsEmptyAndRebuildableSkipsYourCall() {
        let model = Fixtures.model()
        #expect(model.selectedPaths.isEmpty)
        model.selectRebuildable()
        let yourCall = Set(model.recommendations.filter { $0.label == .yourCall }.flatMap { $0.items.map(\.path) })
        #expect(!model.selectedPaths.isEmpty)
        #expect(model.selectedPaths.isDisjoint(with: yourCall))
    }

    @Test func appThatMustQuitCannotBeTicked() throws {
        let model = Fixtures.model()
        let chrome = try #require(model.recommendations.first { $0.quitFirst.contains("com.google.Chrome") })
        #expect(model.tickablePaths(chrome).isEmpty)
        model.selectedPaths.insert(chrome.items[0].path)
        #expect(!model.chosenItems.contains { $0.path == chrome.items[0].path })
    }

    @Test func protectedPathIsNeverChosen() {
        let model = Fixtures.model()
        let protected = Fixtures.home + "/Documents/Taxes/archive.zip"
        #expect(model.blockReason(protected) != nil)
    }

    @Test func commandOnlyRecommendationHasNoTickablePaths() {
        let model = Fixtures.model()
        for rec in model.recommendations where rec.command != nil {
            #expect(model.tickablePaths(rec).isEmpty)
        }
    }

    @Test func confirmedTrashMovesOnlyInTheFixtureAndRecordsHistory() throws {
        let model = Fixtures.model()
        let before = model.history.count
        let rec = try #require(model.recommendations.first { $0.label == .safe && model.tickablePaths($0).count > 0 })
        model.selectedPaths = Set(model.tickablePaths(rec))
        let items = model.chosenItems
        model.askToTrash(items)
        #expect(model.showTrashConfirm)
        model.confirmTrash()
        #expect(model.history.count == before + 1)
        #expect(model.selectedPaths.isEmpty)
        #expect(!model.recommendations.contains { $0.id == rec.id && $0.items.map(\.path) == rec.items.map(\.path) })
        #expect(!FileManager.default.fileExists(atPath: Fixtures.home))
    }

    @Test func putBackOfMissingItemKeepsItListedAndShowsNotice() throws {
        let model = Fixtures.model()
        let record = try #require(model.history.first { $0.items.contains { $0.trashedPath.contains("missing") } })
        let item = try #require(record.items.first { $0.trashedPath.contains("missing") })
        model.putBack(item, from: record)
        #expect(model.notice != nil)
        let stored = model.history.first { $0.id == record.id }?.items.first { $0.originalPath == item.originalPath }
        #expect(stored?.putBack == false)
    }

    @Test func putBackOfPresentItemMarksItDone() throws {
        let model = Fixtures.model()
        let record = try #require(model.history.first { $0.items.contains { !$0.trashedPath.contains("missing") } })
        let item = try #require(record.items.first { !$0.trashedPath.contains("missing") })
        model.putBack(item, from: record)
        let stored = model.history.first { $0.id == record.id }?.items.first { $0.originalPath == item.originalPath }
        #expect(stored?.putBack == true)
    }

    @Test func fixtureModelNeverTouchesFinderOrSettingsForReal() {
        let model = Fixtures.model()
        model.showInFinder("/Users/demo/Movies")
        model.openFullDiskAccessSettings()
        #expect(model.fixtureLog.contains("finder:/Users/demo/Movies"))
        #expect(model.fixtureLog.contains("open-full-disk-access"))
    }

    @Test func memoryQuitIsPretendInFixtures() throws {
        let model = Fixtures.model()
        let app = try #require(MemoryFixture.standard.apps.first)
        model.memory.quit(app)  // would quit a real app if this weren't a fixture
        #expect(model.isFixture)
    }
}
