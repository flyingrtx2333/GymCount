import XCTest

final class WeeklyLeaderboardTests: XCTestCase {
    #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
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
    #else
    @MainActor func testStoreTrendsOmitLeaderboardWithPreviousOptIn() {
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=weekly-store",
                               "-weeklyBoard.enabled", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.recordTab(3).tap()
        XCTAssertTrue(app.buttons["trend-metric"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["trend-period-filter"].isHittable)
        XCTAssertFalse(app.buttons["Weekly Training"].exists)
        XCTAssertFalse(app.buttons["Join leaderboard"].exists)
    }
    #endif
}
