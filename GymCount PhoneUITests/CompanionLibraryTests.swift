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
        library.tap()
        XCTAssertTrue(app.navigationBars["健身伴侣"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["companion-option-lili"].waitForExistence(timeout: 5))
    }

    private func tap(_ element: XCUIElement) {
        for _ in 0..<4 {
            if element.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        element.tap()
    }

    func testSelectPreviewHideAndRestore() {
        continueAfterFailure = false
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=library-" + UUID().uuidString,
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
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
        let curl = app.buttons["companion-mode-curl"]
        tap(curl)
        XCTAssertTrue(curl.isSelected)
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
