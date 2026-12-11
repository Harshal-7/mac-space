import Foundation
import Testing

@testable import MacSpaceCore

@Suite struct MemoryTests {
    @Test func groupsHelpersWithTheirApp() {
        let users = MemoryUsers.group([
            ("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", 500),
            (
                "/Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper",
                300
            ),
            ("/opt/homebrew/opt/mysql/bin/mysqld", 400),
        ])
        #expect(users.first?.name == "Google Chrome")
        #expect(users.first?.footprint == 800)
        #expect(users.first?.processCount == 2)
        #expect(users.last?.name == "mysqld")
        #expect(users.last?.isApp == false)
    }

    @Test func parsesBrewServicesEvenWithNoticesFirst() {
        let output = """
            ==> Downloading Homebrew API data
            [{"name":"mysql","status":"started","user":"h","file":"/Users/h/Library/LaunchAgents/homebrew.mxcl.mysql.plist","exit_code":0},
             {"name":"mongodb-community","status":"none","user":null,"file":"/opt/homebrew/opt/mongodb-community/homebrew.mxcl.mongodb-community.plist","exit_code":null}]
            """
        let services = BrewServices.parse(output)
        #expect(services.map(\.name) == ["mysql", "mongodb-community"])
        #expect(services[0].isRunning && services[0].startsAtLogin)
        #expect(!services[1].isRunning && !services[1].startsAtLogin)
    }

    @Test func brewActionsAreLimited() {
        #expect(BrewServices.perform("uninstall", "mysql").ok == false)
        #expect(BrewServices.perform("stop", "mysql; rm -rf ~").ok == false)
    }

    @Test func memoryNumbersLookSane() {
        let summary = MemorySummary.current()
        #expect(summary.total > 0)
        #expect(summary.used > 0 && summary.used <= summary.total)
        #expect(ByteFormat.memory(8 * 1_073_741_824) == "8 GB")
    }
}
