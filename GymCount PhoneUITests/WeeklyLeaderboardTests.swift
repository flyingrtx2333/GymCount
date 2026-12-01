import XCTest

final class WeeklyLeaderboardTests: XCTestCase {
    @MainActor func testOpeningLeaderboardDoesNotEnrollPlayer() {
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=weekly-consent", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.recordTab(3).tap()
        let trophy = app.buttons["Weekly Training"]
        XCTAssertTrue(trophy.waitForExistence(timeout: 8))
        trophy.tap()
        XCTAssertTrue(app.buttons["Join leaderboard"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        trophy.tap()
        XCTAssertTrue(app.buttons["Join leaderboard"].waitForExistence(timeout: 5))
    }
}
