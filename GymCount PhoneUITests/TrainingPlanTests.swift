import XCTest

@MainActor
final class TrainingPlanTests: XCTestCase {
    private func launch(chinese: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=plan-" + UUID().uuidString,
                               "-AppleLanguages", chinese ? "(zh-Hans)" : "(en)",
                               "-AppleLocale", chinese ? "zh_CN" : "en_US", "-records.appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["plan-heading"].waitForExistence(timeout: 10))
        return app
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ item: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 {
            if item.exists && item.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(item.isHittable, item.description)
        item.tap()
    }

    func testGreetingRespondsOnlyOnTodayAndKeepsActionsReachable() {
        let app = launch(chinese: true)
        let greeting = app.buttons["plan-companion"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 5))
        XCTAssertEqual(greeting.label, "星澜")
        XCTAssertEqual(greeting.value as? String, "嗨，欢迎来训练！")
        for id in ["plan-primary", "plan-create", "plan-free"] {
            let button = app.buttons[id]
            XCTAssertTrue(button.isHittable)
            XCTAssertLessThanOrEqual(button.frame.maxY, app.tabBars.firstMatch.frame.minY)
        }
        greeting.tap()
        XCTAssertEqual(greeting.value as? String, "我陪你一下一下练。")
        snapshot(app, "welcome-reply")
        let weekday = Calendar.current.component(.weekday, from: .now)
        app.buttons["plan-weekday-\(weekday % 7 + 1)"].tap()
        XCTAssertTrue(greeting.waitForNonExistence(timeout: 3))
        app.buttons["plan-today"].tap()
        XCTAssertTrue(greeting.waitForExistence(timeout: 3))
        XCTAssertEqual(greeting.value as? String, "嗨，欢迎来训练！")
        app.buttons["plan-free"].tap()
        XCTAssertTrue(app.buttons["live-training-exercise-picker"].waitForExistence(timeout: 5))
        app.buttons["free-training-back"].tap()
        XCTAssertTrue(greeting.waitForExistence(timeout: 5))
    }

    func testTouchCompanionOnToday() {
        let app = launch(chinese: true)
        let portrait = app.buttons["plan-companion"]
        XCTAssertTrue(portrait.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.8)
        portrait.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)).tap()
        XCTAssertEqual(portrait.value as? String, "嗯？我在听。")
        Thread.sleep(forTimeInterval: 0.35)
        snapshot(app, "HomeHead")
        XCTAssertTrue(app.buttons["plan-free"].isHittable)
        XCTAssertTrue(app.buttons["plan-primary"].isHittable)
    }

    func testFreeTrainingGreetingAndManualEntry() {
        let app = launch(chinese: true)
        app.buttons["plan-free"].tap()
        let greeting = app.buttons["free-training-companion"]
        let picker = app.buttons["live-training-exercise-picker"]
        let start = app.buttons["live-training-start"]
        let manual = app.buttons["free-training-manual"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["live-training-status"].exists)
        for button in [picker, start, manual] {
            XCTAssertTrue(button.isHittable)
            XCTAssertLessThanOrEqual(button.frame.maxY, app.tabBars.firstMatch.frame.minY)
        }
        let initial = greeting.value as? String
        greeting.tap()
        XCTAssertEqual(greeting.value as? String, "我陪你一下一下练。")
        XCTAssertFalse(app.staticTexts["live-training-count"].exists)
        greeting.tap()
        XCTAssertNotEqual(greeting.value as? String, initial)
        XCTAssertEqual(greeting.value as? String, "选个喜欢的动作吧。")
        picker.tap()
        app.buttons["深蹲"].tap()
        app.buttons["live-training-exercise-apply"].tap()
        XCTAssertEqual(picker.value as? String, "深蹲")
        manual.tap()
        let exercise = app.buttons["record-set-exercise-0"]
        XCTAssertTrue(exercise.waitForExistence(timeout: 5))
        XCTAssertEqual(exercise.value as? String, "深蹲")
    }

    func testAdoptRecommendationAndPersist() {
        let app = launch()
        let weekday = Calendar.current.component(.weekday, from: .now)
        app.buttons["plan-primary"].tap()
        if ![2, 4, 6].contains(weekday) { tap(app.buttons["plan-choose-weekday-\(weekday)"], in: app) }
        tap(app.buttons["plan-gear-dumbbell"], in: app)
        app.buttons["plan-preview"].tap()
        let row = app.buttons["plan-preview-weekday-\(weekday)"]
        tap(row, in: app)
        XCTAssertTrue(app.buttons["plan-edit-squat"].exists)
        XCTAssertTrue(app.buttons["plan-edit-bench_press"].exists)
        XCTAssertFalse(app.buttons["plan-edit-deadlift"].exists)
        app.buttons["plan-day-save"].tap()
        app.buttons["plan-adopt"].tap()
        XCTAssertTrue(app.staticTexts["plan-progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["plan-progress"].label, "0/6 sets")
        let partner = app.buttons["plan-companion"]
        let primary = app.buttons["plan-primary"], free = app.buttons["plan-free"]
        XCTAssertTrue(primary.isHittable && free.isHittable && partner.isHittable)
        XCTAssertLessThanOrEqual(app.staticTexts["plan-progress"].frame.maxX, partner.frame.minX)
        XCTAssertLessThanOrEqual(primary.frame.maxX, free.frame.minX)
        XCTAssertEqual(primary.frame.midY, free.frame.midY, accuracy: 1)
        XCTAssertLessThanOrEqual(max(primary.frame.maxY, free.frame.maxY), app.tabBars.firstMatch.frame.minY)
        XCTAssertEqual(partner.value as? String, "Ready to train together?")
        partner.tap()
        XCTAssertEqual(partner.value as? String, "Right here with you, rep by rep.")
        XCTAssertEqual(app.staticTexts["plan-progress"].label, "0/6 sets")
        snapshot(app, "welcome-planned")
        free.tap()
        XCTAssertTrue(app.buttons["free-training-back"].waitForExistence(timeout: 5))
        app.buttons["free-training-back"].tap()
        XCTAssertTrue(partner.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertEqual(app.staticTexts["plan-progress"].label, "0/6 sets")
    }

    func testQuickEditChangesMovementAndTargets() {
        let app = launch()
        let weekday = Calendar.current.component(.weekday, from: .now)
        app.buttons["plan-primary"].tap()
        if ![2, 4, 6].contains(weekday) { tap(app.buttons["plan-choose-weekday-\(weekday)"], in: app) }
        tap(app.buttons["plan-gear-dumbbell"], in: app)
        app.buttons["plan-preview"].tap()
        app.buttons["plan-adopt"].tap()
        tap(app.buttons["plan-adjust-squat"], in: app)
        app.buttons["plan-movement-picker"].tap()
        app.buttons["Deadlift"].tap()
        app.buttons["plan-movement-sets-Increment"].tap()
        app.buttons["plan-movement-reps-Increment"].tap()
        app.buttons["plan-movement-save"].tap()
        XCTAssertTrue(app.buttons["plan-train-deadlift"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["plan-train-squat"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["plan-adjust-deadlift"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["plan-progress"].label, "0/7 sets")
        XCTAssertTrue(app.buttons["plan-train-deadlift"].label.contains("9"))
    }

    func testManualDayLogsOneSetAndOpensItsRecord() {
        let app = launch()
        let weekday = Calendar.current.component(.weekday, from: .now)
        app.buttons["plan-create"].tap()
        tap(app.buttons["week-edit-\(weekday)"], in: app)
        app.buttons["plan-add-exercise"].tap()
        app.buttons["plan-movement-picker"].tap()
        app.buttons["Deadlift"].tap()
        let decrease = app.buttons["plan-movement-sets-Decrement"]
        decrease.tap()
        decrease.tap()
        app.buttons["plan-movement-save"].tap()
        app.buttons["plan-repeat"].tap()
        app.buttons["This day only"].tap()
        app.buttons["plan-day-save"].tap()
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["plan-progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["plan-progress"].label, "0/1 sets")
        app.buttons["plan-primary"].tap()
        let weight = app.textFields["record-set-1-weight-field"], reps = app.textFields["record-set-1-reps-field"]
        weight.tap()
        weight.typeText("10")
        reps.tap()
        reps.typeText("8")
        app.buttons["save-record"].tap()
        XCTAssertTrue(app.staticTexts["Today's goal met"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["plan-progress"].label, "1/1 sets")
        let first = app.buttons["plan-companion"]
        let shown = NSPredicate(format: "value == %@", "Our first session together.")
        expectation(for: shown, evaluatedWith: first)
        waitForExpectations(timeout: 5)
        app.buttons["plan-primary"].tap()
        XCTAssertTrue(app.buttons["history-record"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["history-record"].firstMatch.tap()
        XCTAssertTrue(app.buttons["record-more-actions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["companion-highlight"].waitForExistence(timeout: 5))
        snapshot(app, "Highlight")
    }

    func testRestDayAndWeekNavigation() {
        let app = launch(chinese: true)
        let weekday = Calendar.current.component(.weekday, from: .now)
        app.buttons["plan-primary"].tap()
        if [2, 4, 6].contains(weekday) { app.buttons["plan-choose-weekday-\(weekday)"].tap() }
        let barbell = app.buttons["plan-gear-barbell"], dumbbell = app.buttons["plan-gear-dumbbell"]
        barbell.tap()
        dumbbell.tap()
        XCTAssertFalse(app.buttons["plan-preview"].isEnabled)
        barbell.tap()
        dumbbell.tap()
        XCTAssertTrue(app.buttons["plan-preview"].isEnabled)
        snapshot(app, "recommendation-input")
        app.buttons["plan-preview"].tap()
        XCTAssertTrue(app.buttons["plan-adopt"].waitForExistence(timeout: 5))
        snapshot(app, "recommendation-week")
        app.buttons["plan-adopt"].tap()
        XCTAssertTrue(app.staticTexts["今天休息"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["plan-companion"].value as? String, "今天一起放松吧。")
        XCTAssertTrue(app.staticTexts["下次训练"].exists)
        snapshot(app, "rest-day")
        app.buttons["plan-week"].tap()
        app.buttons["下一周"].tap()
        XCTAssertTrue(app.buttons["week-edit-\(weekday)"].exists)
        snapshot(app, "weekly-editor")
        app.navigationBars.buttons["完成"].tap()
        app.buttons["plan-free"].tap()
        XCTAssertTrue(app.buttons["live-training-exercise-picker"].waitForExistence(timeout: 5))
        app.buttons["free-training-back"].tap()
        XCTAssertTrue(app.staticTexts["今天休息"].waitForExistence(timeout: 5))
    }

    func testAccessiblePlanControls() {
        let app = launch()
        let weekday = Calendar.current.component(.weekday, from: .now)
        app.buttons["plan-primary"].tap()
        if ![2, 4, 6].contains(weekday) { tap(app.buttons["plan-choose-weekday-\(weekday)"], in: app) }
        app.buttons["plan-preview"].tap()
        app.buttons["plan-adopt"].tap()
        XCTAssertTrue(app.staticTexts["plan-progress"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["plan-week-menu"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["plan-companion"].exists)
        snapshot(app, "welcome-accessibility")
        tap(app.buttons["plan-free"], in: app)
        XCTAssertTrue(app.buttons["free-training-back"].waitForExistence(timeout: 5))
        tap(app.buttons["free-training-back"], in: app)
        XCTAssertTrue(app.staticTexts["plan-heading"].waitForExistence(timeout: 5))
    }
}
