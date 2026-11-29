import XCTest

final class LocalizedNavigationTests: XCTestCase {
    @MainActor func testEnglish() {
        check("en", region: "en_US", records: "Records", trends: "Trends", settings: "Settings",
              training: "Training", apply: "Apply", muscle: "Muscle Groups",
              trainingTitles: ["Start training on your watch", "Start on your watch",
                               "Pair your Apple Watch", "Install the Watch app", "Update the Watch app"])
    }

    @MainActor func testKorean() {
        check("ko", region: "ko_KR", records: "기록", trends: "추이", settings: "설정",
              training: "운동", apply: "적용", muscle: "근육 부위",
              trainingTitles: ["Apple Watch에서 운동을 시작하세요", "Apple Watch에서 시작",
                               "Apple Watch 페어링", "워치 앱 설치", "워치 앱 업데이트"])
    }

    @MainActor func testTraditionalChinese() {
        check("zh-Hant", region: "zh_TW", records: "記錄", trends: "趨勢", settings: "設定",
              training: "訓練", apply: "套用", muscle: "肌群",
              trainingTitles: ["在 Apple Watch 上開始訓練", "從手錶開始",
                               "配對 Apple Watch", "安裝手錶版", "更新手錶版"])
    }

    @MainActor private func check(
        _ language: String, region: String, records: String, trends: String,
        settings: String, training: String, apply: String, muscle: String, trainingTitles: [String]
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
        let trainingTitle = app.staticTexts["live-training-idle-title"]
        XCTAssertTrue(trainingTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(trainingTitles.contains(trainingTitle.label), trainingTitle.label)
        attach(app, name: language + "-training")
    }

    @MainActor private func attach(_ app: XCUIApplication, name: String) {
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = name
        evidence.lifetime = .keepAlways
        add(evidence)
    }
}
