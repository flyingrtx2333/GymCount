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
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons.matching(identifier: "Training").firstMatch.tap()
        app.buttons["plan-free"].tap()
        let picker = app.buttons["live-training-exercise-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.value as? String, "Bench Press")
        let apply = app.buttons["live-training-exercise-apply"]
        let squat = app.buttons["Squat"]
        let cancel = app.navigationBars.buttons["Cancel"]
        picker.tap()
        XCTAssertTrue(app.navigationBars["Choose exercise"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Bench Press"].isSelected)
        XCTAssertFalse(app.buttons["Non-workout Activity"].exists)
        for name in ["Barbell Row", "Deadlift"] {
            // The live picker lists only exercises that can start on Watch.
            XCTAssertFalse(app.buttons[name].exists)
        }
        XCTAssertTrue(squat.isEnabled)
        squat.tap()
        XCTAssertTrue(squat.isSelected)
        cancel.tap()
        XCTAssertEqual(picker.value as? String, "Bench Press")
        picker.tap()
        XCTAssertTrue(app.buttons["Bench Press"].isSelected)
        squat.tap()
        apply.tap()
        XCTAssertEqual(picker.value as? String, "Squat")
        picker.tap()
        XCTAssertTrue(squat.isSelected)
        cancel.tap()
        app.buttons["live-training-start"].tap()
        XCTAssertTrue(app.staticTexts["Open the companion Watch app and keep your iPhone and Watch connected"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["live-training-count"].exists)
        attach(app, name: "phone-selected-squat")
    }

    @MainActor func testChineseTrainingExerciseChoices() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for largeText in [false, true] {
            app.launchArguments = ["--isolated-ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                                   "-records.appearance", "dark"]
            if largeText {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.buttons.matching(identifier: "训练").firstMatch.tap()
            app.buttons["plan-free"].tap()
            let picker = app.buttons["live-training-exercise-picker"]
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.tap()
            XCTAssertTrue(app.navigationBars["选择动作"].waitForExistence(timeout: 5))
            if !largeText {
                app.buttons["exercise-filter-tags"].tap()
                app.buttons["手臂"].tap()
                app.buttons["哑铃"].tap()
                XCTAssertFalse(app.buttons["卧推"].exists)
            }
            let hammer = app.buttons["哑铃锤式弯举"]
            let choices = app.scrollViews["record-selection-content"]
            let apply = app.buttons["live-training-exercise-apply"]
            for _ in 0..<6 {
                if hammer.exists && hammer.isHittable && hammer.frame.maxY <= apply.frame.minY - 8 { break }
                choices.swipeUp()
            }
            XCTAssertTrue(hammer.isHittable)
            XCTAssertLessThanOrEqual(hammer.frame.maxY, apply.frame.minY - 8)
            hammer.tap()
            XCTAssertTrue(hammer.isSelected)
            attach(app, name: largeText ? "training-exercises-zh-Hans-large-type" : "training-exercises-zh-Hans")
            apply.tap()
            XCTAssertEqual(picker.value as? String, "哑铃锤式弯举")
            app.terminate()
        }
    }

    @MainActor func testTrainingSearchCombinesWithTags() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons.matching(identifier: "Training").firstMatch.tap()
        app.buttons["plan-free"].tap()
        let picker = app.buttons["live-training-exercise-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let tags = app.buttons["exercise-filter-tags"]
        let apply = app.buttons["live-training-exercise-apply"]
        let hammer = app.buttons["Dumbbell Hammer Curl"]
        tags.tap()
        app.buttons["Chest"].tap()
        app.buttons["Dumbbell"].tap()
        XCTAssertTrue(app.staticTexts["No matching exercises"].exists)
        XCTAssertFalse(apply.isEnabled)
        app.buttons["Arms"].tap()
        XCTAssertTrue(app.buttons["Chest"].isSelected)
        XCTAssertTrue(app.buttons["Arms"].isSelected)
        tags.tap()

        let search = app.textFields["exercise-search"]
        search.tap()
        search.typeText("CuRL\n")
        XCTAssertTrue(app.buttons["Dumbbell Curl"].exists)
        XCTAssertFalse(app.buttons["Dumbbell Shoulder Press"].exists)
        XCTAssertFalse(app.buttons["Bench Press"].exists)
        XCTAssertFalse(apply.isEnabled)
        hammer.tap()
        apply.tap()
        XCTAssertEqual(picker.value as? String, "Dumbbell Hammer Curl")

        picker.tap()
        XCTAssertTrue(hammer.isSelected)
        XCTAssertFalse(app.buttons["Squat"].exists)
        XCTAssertTrue(app.buttons["Dumbbell Shoulder Press"].exists)
        search.tap()
        search.typeText("press\n")
        XCTAssertFalse(hammer.exists)
        XCTAssertFalse(apply.isEnabled)
        app.buttons["Clear search"].tap()
        XCTAssertTrue(hammer.isSelected)
        app.buttons["exercise-filter-clear"].tap()
        XCTAssertTrue(app.buttons["Squat"].exists)
        app.navigationBars.buttons["Cancel"].tap()
        picker.tap()
        XCTAssertTrue(hammer.isSelected)
        XCTAssertFalse(app.buttons["Squat"].exists)
        app.buttons["exercise-filter-clear"].tap()
        apply.tap()
        picker.tap()
        XCTAssertTrue(hammer.isSelected)
        XCTAssertTrue(app.buttons["Squat"].exists)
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
        app.buttons["plan-free"].tap()
        let picker = app.buttons["live-training-exercise-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.label, exercisePicker)
        attach(app, name: language + "-training")
        picker.tap()
        XCTAssertTrue(app.navigationBars[exercisePicker].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["live-training-exercise-apply"].label, apply)
    }

    @MainActor private func attach(_ app: XCUIApplication, name: String) {
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = name
        evidence.lifetime = .keepAlways
        add(evidence)
    }
}
