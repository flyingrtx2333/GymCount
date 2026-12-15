import XCTest

@MainActor
final class CompanionLibraryTests: XCTestCase {
    private let app = XCUIApplication()

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func openLibrary() {
        let settings = app.recordTab(2)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let library = app.buttons["settings-companion-library"]
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        XCTAssertTrue(library.label.contains("健身伴侣"))
        tap(library)
        XCTAssertTrue(app.navigationBars["健身伴侣"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["companion-option-lili"].waitForExistence(timeout: 5))
    }

    private func tap(_ element: XCUIElement) {
        for _ in 0..<4 {
            if element.isHittable { break }
            if element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(element.isHittable)
        element.tap()
    }

    private func launchLibraryTest() {
        continueAfterFailure = false
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=library-" + UUID().uuidString,
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
    }

    func testBrowseExercisesAndCompareCharacters() {
        launchLibraryTest()
        openLibrary()
        let workout = app.buttons["companion-mode-workout"]
        let exercise = app.buttons["companion-exercise"]
        tap(workout)
        XCTAssertEqual(exercise.value as? String, "哑铃弯举")
        tap(app.buttons["companion-previous"])
        XCTAssertEqual(exercise.value as? String, "俄罗斯转体")
        tap(app.buttons["companion-next"])
        XCTAssertEqual(exercise.value as? String, "哑铃弯举")
        tap(exercise)
        let squat = app.buttons["深蹲"]
        XCTAssertTrue(squat.waitForExistence(timeout: 4))
        capture("Exercises")
        squat.tap()
        XCTAssertEqual(exercise.value as? String, "深蹲")
        capture("LiliSquat")
        let preview = app.descendants(matching: .any)["companion-showcase"].firstMatch
        let start = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.57, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 50, dy: 0)))
        let angle = preview.value as? String
        XCTAssertNotEqual(angle, "0°")
        tap(app.buttons["companion-option-xinglan"])
        XCTAssertEqual(exercise.value as? String, "深蹲")
        XCTAssertEqual(preview.value as? String, angle)
        // Capture the loaded model mid-rep, not its first frame.
        Thread.sleep(forTimeInterval: 1.3)
        capture("XinglanSquat")
        tap(app.buttons["companion-next"])
        XCTAssertEqual(exercise.value as? String, "哑铃保加利亚深蹲")
        XCTAssertEqual(preview.value as? String, "0°")
        Thread.sleep(forTimeInterval: 0.8)
        capture("Split")
        tap(app.buttons["companion-mode-wave"])
        XCTAssertFalse(exercise.exists)
        tap(workout)
        XCTAssertEqual(exercise.value as? String, "哑铃保加利亚深蹲")
        tap(app.buttons["companion-next"])
        XCTAssertEqual(exercise.value as? String, "卧推")
        Thread.sleep(forTimeInterval: 0.8)
        capture("Bench")
    }

    func testSelectPreviewHideAndRestore() {
        launchLibraryTest()
        let greeting = app.buttons["plan-companion"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "栗栗")
        openLibrary()
        let original = app.buttons["companion-option-lili"]
        let star = app.buttons["companion-option-xinglan"]
        XCTAssertTrue(original.isSelected)
        tap(star)
        XCTAssertTrue(star.isSelected)
        XCTAssertFalse(original.isSelected)
        let preview = app.descendants(matching: .any)["companion-showcase"].firstMatch
        XCTAssertEqual(preview.label, "星澜")
        let closeup = app.buttons["companion-mode-closeup"]
        tap(closeup)
        XCTAssertTrue(closeup.isSelected)
        XCTAssertEqual(preview.label, "星澜")
        capture("Closeup")
        let workout = app.buttons["companion-mode-workout"]
        tap(workout)
        XCTAssertTrue(workout.isSelected)
        XCTAssertFalse(closeup.isSelected)
        capture("Curl")
        let start = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -86, dy: 0)))
        XCTAssertNotEqual(preview.value as? String, "0°")
        app.buttons["companion-replay"].tap()
        XCTAssertEqual(preview.value as? String, "0°")

        app.terminate()
        app.launch()
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "星澜")
        capture("Welcome")
        app.buttons["plan-free"].tap()
        let free = app.buttons["free-training-companion"]
        XCTAssertTrue(free.waitForExistence(timeout: 5))
        XCTAssertEqual(free.label, "星澜")

        openLibrary()
        let toggle = app.switches["companion-visible"].firstMatch
        tap(toggle)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["plan-free"].waitForExistence(timeout: 10))
        XCTAssertFalse(greeting.exists)
        app.buttons["plan-free"].tap()
        XCTAssertTrue(app.staticTexts["live-training-welcome"].waitForExistence(timeout: 5))
        XCTAssertFalse(free.exists)

        openLibrary()
        XCTAssertTrue(star.isSelected)
        XCTAssertEqual(toggle.value as? String, "0")
        tap(toggle)
        XCTAssertEqual(toggle.value as? String, "1")
        tap(original)
        XCTAssertTrue(original.isSelected)
        app.terminate()
        app.launch()
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "栗栗")
    }
}
