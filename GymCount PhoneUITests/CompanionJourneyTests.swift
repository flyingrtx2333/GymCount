import XCTest

@MainActor
final class CompanionJourneyTests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ language: String = "zh-Hans", large: Bool = false) {
        continueAfterFailure = false
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=journey-" + UUID().uuidString,
                               "-AppleLanguages", "(\(language))", "-AppleLocale", language == "ko" ? "ko_KR" : "zh_CN",
                               "-records.appearance", large ? "dark" : "light"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["plan-companion"].waitForExistence(timeout: 12))
        checkAutomaticFlow()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func press(_ id: String) {
        let button = app.buttons[id].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), id)
        for _ in 0..<5 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    private func checkAutomaticFlow() {
        for id in ["journey-open", "journey-schedule", "journey-confirm", "journey-preferences"] {
            XCTAssertFalse(app.buttons[id].exists)
        }
    }

    func testAutomaticMemoryAfterSavingAndRelaunch() {
        launch()
        let partner = app.buttons["plan-companion"]
        let before = partner.value as? String
        shot("Home")
        press("plan-free")
        press("free-training-manual")
        let reps = app.textFields["record-set-1-reps-field"]
        let weight = app.textFields["record-set-1-weight-field"]
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        if weight.exists { weight.tap(); weight.typeText("8") }
        reps.tap()
        reps.typeText("9")
        press("save-record")
        if app.buttons["free-training-back"].waitForExistence(timeout: 2) { press("free-training-back") }
        XCTAssertTrue(app.staticTexts["journey-today-reps"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["journey-today-reps"].label, "今日 9 次")
        XCTAssertTrue(partner.waitForExistence(timeout: 5))
        let first = "第一次一起练，记好啦。"
        XCTAssertNotEqual(before, first)
        let saved = NSPredicate(format: "value == %@", first)
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: saved, object: partner)], timeout: 5) == .completed)
        checkAutomaticFlow()
        XCTAssertFalse(app.buttons["plan-create"].exists)
        XCTAssertFalse(app.buttons["plan-primary"].exists)
        XCTAssertTrue(app.buttons["plan-week"].isHittable)
        XCTAssertTrue(app.buttons["plan-free"].isHittable)
        shot("Saved")
        app.terminate()
        app.launch()
        XCTAssertTrue(partner.waitForExistence(timeout: 10))
        XCTAssertTrue(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: saved, object: partner)], timeout: 5) == .completed)
        press("plan-free")
        let free = app.buttons["free-training-companion"]
        XCTAssertTrue(free.waitForExistence(timeout: 5))
        XCTAssertTrue((free.value as? String)?.contains("9") == true)
        checkAutomaticFlow()
        shot("Recall")
        press("live-training-exercise-picker")
        app.buttons["深蹲"].tap()
        press("live-training-exercise-apply")
        XCTAssertEqual(free.value as? String, "今天想怎么练？")
        press("free-training-back")
        press("plan-week")
        XCTAssertTrue(app.buttons["week-recommend"].waitForExistence(timeout: 6))
        press("完成")
        app.recordTab(1).tap()
        XCTAssertTrue(app.buttons["record-week-today"].waitForExistence(timeout: 6))
        shot("Records")
    }

    func testKoreanAccessibilityAndTraditionalChinese() {
        launch("ko", large: true)
        shot("Korean-Large")
        press("plan-free")
        XCTAssertTrue(app.buttons["free-training-companion"].waitForExistence(timeout: 5))
        checkAutomaticFlow()
        app.terminate()
        launch("zh-Hant")
        XCTAssertTrue(app.buttons["plan-free"].exists)
        shot("Traditional")
    }
}
