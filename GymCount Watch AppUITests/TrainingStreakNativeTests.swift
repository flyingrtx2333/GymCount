import XCTest

final class TrainingStreakNativeTests: XCTestCase {
    @MainActor func testHistoryStreak() {
        continueAfterFailure = false
        for language in ["zh-Hans", "en"] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_US" : "zh_CN"]
            let settings = Data(#"{"defaultWeight":70,"dumbbellWeight":0,"autoDetectionEnabled":true,"healthKitSyncEnabled":false}"#.utf8)
            app.launchArguments += ["-is_first_launch", "YES", "-app_settings",
                                    "<" + settings.map { String(format: "%02x", $0) }.joined() + ">"]
            app.launch()
            let streak = app.descendants(matching: .any).matching(identifier: "workout.streak").firstMatch
            XCTAssertFalse(streak.exists)
            XCTAssertTrue(app.buttons["workout.start.bench_press"].isHittable)
            XCTAssertTrue(app.buttons["workout.start.deadlift"].exists)
            XCTAssertFalse(app.buttons["workout.start.deadlift"].isEnabled)
            app.buttons[language == "en" ? "History" : "历史"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(streak.waitForExistence(timeout: 12))
            XCTAssertNotNil(streak.label.range(of: "[0-9]+", options: .regularExpression))
            let image = XCTAttachment(screenshot: app.screenshot()); image.name = "watch-streak-\(language)"; image.lifetime = .keepAlways; add(image)
            let tree = XCTAttachment(string: app.debugDescription); tree.name = "watch-streak-\(language)-AX"; tree.lifetime = .keepAlways; add(tree)
            app.terminate()
        }
    }
}
