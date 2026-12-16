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
        XCTAssertTrue(app.buttons["journey-open"].waitForExistence(timeout: 12))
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

    func testAppointmentAndJournalSurviveRelaunch() {
        launch()
        shot("Home")
        press("journey-schedule")
        press("journey-later")
        shot("Date")
        press("journey-confirm")
        XCTAssertTrue(app.staticTexts["journey-confirmed"].waitForExistence(timeout: 5))
        let later = app.buttons["journey-schedule"].label
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["journey-schedule"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["journey-schedule"].label, later)
        press("journey-schedule")
        press("journey-tomorrow")
        press("journey-confirm")
        XCTAssertTrue(app.staticTexts["journey-confirmed"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(app.buttons["journey-schedule"].label, later)
        press("journey-open")
        XCTAssertTrue(app.staticTexts["journey-days"].waitForExistence(timeout: 5))
        shot("Journal")
        press("journey-preferences")
        let nickname = app.textFields["journey-nickname"]
        XCTAssertTrue(nickname.waitForExistence(timeout: 5))
        nickname.tap()
        nickname.typeText("Sky")
        press("journey-save-preferences")
        press("journey-close")
        XCTAssertTrue(app.buttons["plan-companion"].waitForExistence(timeout: 5))
        XCTAssertTrue((app.buttons["plan-companion"].value as? String)?.contains("Sky") == true)
        press("journey-schedule")
        press("journey-cancel")
        XCTAssertTrue(app.buttons["journey-schedule"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["journey-schedule"].label, "约下次")
    }

    func testSavedSetAndJournalLink() {
        launch()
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
        shot("Saved")
        press("journey-open")
        XCTAssertTrue(app.staticTexts["journey-days"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["journey-days"].label, "一起练了 1 天")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'journey-record-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        shot("FirstEntry")
        row.tap()
        XCTAssertTrue(app.buttons["record-more-actions"].waitForExistence(timeout: 6))
    }

    func testKoreanAccessibilityAndTraditionalChinese() {
        launch("ko", large: true)
        shot("Korean-Large")
        press("journey-open")
        XCTAssertTrue(app.staticTexts["journey-days"].waitForExistence(timeout: 5))
        shot("Korean-Journal")
        app.terminate()
        launch("zh-Hant")
        XCTAssertEqual(app.buttons["journey-open"].label, "共同日記")
        press("journey-schedule")
        press("journey-custom")
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        shot("Traditional-Date")
    }
}
