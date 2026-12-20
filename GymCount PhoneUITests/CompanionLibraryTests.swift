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

    private func openLibrary(checkCards: Bool = true) {
        let settings = app.recordTab(2)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let library = app.buttons["settings-companion-library"]
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        XCTAssertTrue(library.label.contains("健身伴侣"))
        tap(library)
        XCTAssertTrue(app.navigationBars["健身伴侣"].waitForExistence(timeout: 5))
        guard checkCards else { return }
        XCTAssertTrue(app.buttons["companion-option-xinglan"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["companion-option-feiyu"].exists)
        XCTAssertFalse(app.buttons["companion-option-lili"].exists)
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

    func testVoiceFollowsCompanion() {
        launchLibraryTest()
        openLibrary()
        tap(app.buttons["companion-option-feiyu"])
        app.navigationBars["健身伴侣"].buttons.element(boundBy: 0).tap()
        let voice = app.buttons["settings-mandarin-voice"]
        XCTAssertTrue(voice.waitForExistence(timeout: 6))
        XCTAssertEqual(voice.value as? String, "绯羽")
        tap(app.buttons["settings-voice-preview"])
        app.terminate()
        app.launch()
        app.recordTab(2).tap()
        XCTAssertTrue(voice.waitForExistence(timeout: 6))
        XCTAssertEqual(voice.value as? String, "绯羽")
        tap(app.buttons["settings-companion-library"])
        tap(app.buttons["companion-option-xinglan"])
        app.navigationBars["健身伴侣"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(voice.waitForExistence(timeout: 6))
        XCTAssertEqual(voice.value as? String, "小Y")
    }

    func testTouchAndRotate() {
        launchLibraryTest()
        openLibrary()
        let stage = app.descendants(matching: .any)["companion-showcase"].firstMatch
        func waitForValue(_ value: String, timeout: TimeInterval) {
            let check = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: stage)
            wait(for: [check], timeout: timeout)
        }
        for (character, line) in [("xinglan", "嗯？我在听。"), ("feiyu", "嘿，搭档！")] {
            if character == "feiyu" { tap(app.buttons["companion-option-feiyu"]) }
            Thread.sleep(forTimeInterval: 2.8)
            stage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16)).tap()
            waitForValue("0° · " + line, timeout: 2)
            Thread.sleep(forTimeInterval: 0.55)
            capture(character + "Head")
        }
        waitForValue("0°", timeout: 4)
        let start = stage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 60, dy: 0)))
        let angle = stage.value as? String
        XCTAssertNotEqual(angle, "0°")
        XCTAssertTrue(angle?.hasSuffix("°") == true)
        tap(app.buttons["companion-mode-closeup"])
        Thread.sleep(forTimeInterval: 0.8)
        stage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitForValue("0° · 嘿，搭档！", timeout: 2)
        tap(app.buttons["companion-mode-workout"])
        stage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(stage.value as? String, "0°")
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
        let preview = app.descendants(matching: .any)["companion-showcase"].firstMatch
        let start = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.57, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 50, dy: 0)))
        let angle = preview.value as? String
        XCTAssertNotEqual(angle, "0°")
        XCTAssertEqual(preview.label, "星澜")
        capture("XinglanSquat")
        tap(app.buttons["companion-option-feiyu"])
        XCTAssertEqual(preview.label, "绯羽")
        XCTAssertEqual(exercise.value as? String, "深蹲")
        XCTAssertEqual(preview.value as? String, angle)
        Thread.sleep(forTimeInterval: 1.3)
        capture("FeiyuSquat")
        tap(app.buttons["companion-option-xinglan"])
        XCTAssertEqual(preview.label, "星澜")
        XCTAssertEqual(exercise.value as? String, "深蹲")
        XCTAssertEqual(preview.value as? String, angle)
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

    func testLargeBond() {
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=bond-" + UUID().uuidString,
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        openLibrary(checkCards: false)
        let bond = app.descendants(matching: .any)["companion-bond"].firstMatch
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.83))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -app.frame.height * 0.35)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(bond.waitForExistence(timeout: 5))
        XCTAssertTrue(bond.isHittable)
        XCTAssertEqual(bond.value as? String, "初识 · 一起练了 0 天")
        capture("LargeBond")
        let option = app.buttons["companion-option-feiyu"]
        for _ in 0..<3 {
            if option.exists && option.isHittable { break }
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -app.frame.height * 0.45)))
        }
        XCTAssertTrue(option.waitForExistence(timeout: 4))
        option.tap()
        XCTAssertTrue(app.buttons["companion-option-feiyu"].isSelected)
    }

    func testFeiyuSelectionPersists() {
        launchLibraryTest()
        openLibrary()
        let bond = app.descendants(matching: .any)["companion-bond"].firstMatch
        XCTAssertTrue(bond.waitForExistence(timeout: 4))
        XCTAssertEqual(bond.value as? String, "初识 · 一起练了 0 天")
        capture("Bond")
        let option = app.buttons["companion-option-feiyu"]
        tap(option)
        XCTAssertTrue(option.isSelected)
        XCTAssertEqual(bond.value as? String, "初识 · 一起练了 0 天")
        tap(app.buttons["companion-mode-closeup"])
        let preview = app.descendants(matching: .any)["companion-showcase"].firstMatch
        XCTAssertEqual(preview.label, "绯羽")
        Thread.sleep(forTimeInterval: 1.1)
        capture("FeiyuCloseup")
        app.terminate()
        app.launch()
        let greeting = app.buttons["plan-companion"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "绯羽")
        capture("FeiyuWelcome")
        app.buttons["plan-free"].tap()
        let free = app.buttons["free-training-companion"]
        XCTAssertTrue(free.waitForExistence(timeout: 5))
        XCTAssertEqual(free.label, "绯羽")
    }

    func testSelectPreviewHideAndRestore() {
        launchLibraryTest()
        let greeting = app.buttons["plan-companion"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "星澜")
        openLibrary()
        let original = app.buttons["companion-option-xinglan"]
        let feiyu = app.buttons["companion-option-feiyu"]
        XCTAssertTrue(original.isSelected)
        tap(feiyu)
        XCTAssertTrue(feiyu.isSelected)
        XCTAssertFalse(original.isSelected)
        let preview = app.descendants(matching: .any)["companion-showcase"].firstMatch
        XCTAssertEqual(preview.label, "绯羽")
        let closeup = app.buttons["companion-mode-closeup"]
        tap(closeup)
        XCTAssertTrue(closeup.isSelected)
        XCTAssertEqual(preview.label, "绯羽")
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
        XCTAssertEqual(greeting.label, "绯羽")
        capture("Welcome")
        app.buttons["plan-free"].tap()
        let free = app.buttons["free-training-companion"]
        XCTAssertTrue(free.waitForExistence(timeout: 5))
        XCTAssertEqual(free.label, "绯羽")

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
        XCTAssertTrue(feiyu.isSelected)
        XCTAssertEqual(toggle.value as? String, "0")
        tap(toggle)
        XCTAssertEqual(toggle.value as? String, "1")
        tap(original)
        XCTAssertTrue(original.isSelected)
        app.terminate()
        app.launch()
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "星澜")
    }
}
