import XCTest

final class LocalizedNavigationTests: XCTestCase {
    @MainActor func testEnglish() {
        check("en", region: "en_US", records: "Records", trends: "Trends", settings: "Settings",
              training: "Training", apply: "Apply", muscle: "Muscle Groups",
              exercisePicker: "Choose exercise")
    }

    @MainActor func testKorean() {
        check("ko", region: "ko_KR", records: "기록", trends: "추이", settings: "설정",
              training: "운동", apply: "적용", muscle: "근육 부위",
              exercisePicker: "운동 선택")
    }

    @MainActor func testTraditionalChinese() {
        check("zh-Hant", region: "zh_TW", records: "記錄", trends: "趨勢", settings: "設定",
              training: "訓練", apply: "套用", muscle: "肌群",
              exercisePicker: "選擇動作")
    }

    @MainActor func testChooseExerciseAndStartWithoutWatch() {
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons.matching(identifier: "Training").firstMatch.tap()
        let picker = app.buttons["live-training-exercise-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        app.buttons["Squat"].tap()
        XCTAssertTrue(picker.label.contains("Squat") || (picker.value as? String)?.contains("Squat") == true)
        app.buttons["live-training-start"].tap()
        XCTAssertTrue(app.staticTexts["Open the companion Watch app and keep your iPhone and Watch connected"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["live-training-count"].exists)
        attach(app, name: "phone-selected-squat")
    }

    @MainActor private func check(
        _ language: String, region: String, records: String, trends: String,
        settings: String, training: String, apply: String, muscle: String, exercisePicker: String
    ) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=locale-" + language,
                               "--reset-record-view-preferences", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", region]
        app.launch()

        let recordsTab = app.buttons.matching(identifier: records).firstMatch
        XCTAssertTrue(recordsTab.waitForExistence(timeout: 15))
        recordsTab.tap()
        let opener = app.buttons["record-exercise-filter"].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 5))
        opener.tap()
        let applyButton = app.buttons["exercise-filter-apply"]
        XCTAssertTrue(applyButton.waitForExistence(timeout: 5))
        XCTAssertEqual(applyButton.label, apply)
        attach(app, name: language + "-filter")
        app.buttons["exercise-filter-tags"].tap()
        XCTAssertTrue(app.staticTexts[muscle].exists)
        applyButton.tap()

        app.buttons.matching(identifier: trends).firstMatch.tap()
        let trendsTitle = app.staticTexts["trend-heading"]
        XCTAssertTrue(trendsTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(trendsTitle.label, trends)
        attach(app, name: language + "-trends")

        app.buttons.matching(identifier: settings).firstMatch.tap()
        let settingsTitle = app.staticTexts["settings-heading"]
        XCTAssertTrue(settingsTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(settingsTitle.label, settings)

        app.buttons.matching(identifier: training).firstMatch.tap()
        let picker = app.buttons["live-training-exercise-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.label, exercisePicker)
        attach(app, name: language + "-training")
    }

    @MainActor private func attach(_ app: XCUIApplication, name: String) {
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = name
        evidence.lifetime = .keepAlways
        add(evidence)
    }
}
