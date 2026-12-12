import XCTest

/// Visits production pages in an isolated installation; never injects motion or uploads data.
final class AllWatchPagesTests: XCTestCase {
    @MainActor func testSecondaryPagesChinese() { visit(english: false) }
    @MainActor func testSecondaryPagesEnglish() { visit(english: true) }

    @MainActor func testSplitSquatStartsFromWatchHome() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let settings = Data(#"{"defaultWeight":70,"dumbbellWeight":0,"autoDetectionEnabled":true,"healthKitSyncEnabled":false}"#.utf8)
        app.launchArguments = ["-is_first_launch", "YES", "-app_settings",
                               "<" + settings.map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        defer { app.terminate() }
        let clear = app.buttons["workout.filter.clear"]
        if clear.exists { clear.tap() }
        let exercise = app.buttons["workout.start.bulgarian_split_squat"]
        reveal(exercise, app)
        XCTAssertTrue(exercise.isEnabled)
        exercise.tap()
        XCTAssertTrue(app.buttons["weight-input-back"].waitForExistence(timeout: 6))
    }

    @MainActor func testHomeEquipmentAndMuscleFilters() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let settings = Data(#"{"defaultWeight":70,"dumbbellWeight":0,"autoDetectionEnabled":true,"healthKitSyncEnabled":false}"#.utf8)
        app.launchArguments = ["-is_first_launch", "YES", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-app_settings", "<" + settings.map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        defer { app.terminate() }

        let filter = app.buttons["workout.filter"].firstMatch
        let clear = app.buttons["workout.filter.clear"]
        let bench = app.buttons["workout.start.bench_press"]
        let press = app.buttons["workout.start.dumbbell_shoulder_press"]
        let lateral = app.buttons["workout.start.lateral_raise"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        if clear.exists { clear.tap() }
        XCTAssertTrue(bench.isHittable)
        let history = app.buttons["历史"].firstMatch
        let streak = app.descendants(matching: .any)["workout.streak"].firstMatch
        XCTAssertFalse(streak.exists)
        XCTAssertEqual(filter.frame.midY, history.frame.midY, accuracy: 2)
        XCTAssertLessThan(filter.frame.maxX, history.frame.minX)
        shot(app, "home-filter-default")
        history.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        close(app, title: "历史")
        app.openWorkoutSettings()
        close(app, title: "设置")

        filter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let dumbbell = app.buttons["workout.filter.equipment.dumbbell"]
        dumbbell.tap()
        shot(app, "home-filter-options")
        close(app, title: "筛选")
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        XCTAssertEqual(clear.value as? String, "哑铃")
        XCTAssertTrue(press.isHittable)
        XCTAssertTrue(lateral.exists)
        XCTAssertFalse(bench.exists)
        shot(app, "home-filter-dumbbells")

        filter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let chest = app.buttons["workout.filter.muscle.chest"]
        chest.tap()
        close(app, title: "筛选")
        let empty = app.staticTexts["没有匹配的动作"]
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertFalse(press.exists)
        filter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.buttons["workout.filter.equipment.barbell"].tap()
        close(app, title: "筛选")
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        XCTAssertFalse(press.exists)

        filter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        dumbbell.tap()
        let arms = app.buttons["workout.filter.muscle.arms"]
        reveal(arms, app)
        arms.tap()
        close(app, title: "筛选")
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["workout.start.bicep_curl"].exists)
        XCTAssertTrue(app.buttons["workout.start.hammer_curl"].exists)
        XCTAssertFalse(lateral.exists)
        XCTAssertFalse(bench.exists)
        XCTAssertEqual(clear.value as? String, "胸部 · 手臂 · 哑铃")

        press.tap()
        let weightBack = app.buttons["weight-input-back"]
        XCTAssertTrue(weightBack.waitForExistence(timeout: 6))
        weightBack.tap()
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(clear.waitForExistence(timeout: 10))
        XCTAssertEqual(clear.value as? String, "胸部 · 手臂 · 哑铃")
        clear.tap()
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["workout.start.barbell_row"].isEnabled)
        XCTAssertFalse(clear.exists)
    }

    @MainActor func testHomeFilterResetReachesTheBottom() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-is_first_launch", "YES"]
        app.launch()
        defer { app.terminate() }

        let filter = app.buttons["workout.filter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        filter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let reset = app.buttons["workout.filter.reset"].firstMatch
        if reset.exists {
            reveal(reset, app)
            reset.tap()
        }
        let arms = app.buttons["workout.filter.muscle.arms"].firstMatch
        reveal(arms, app)
        arms.tap()
        reveal(reset, app)
        app.swipeUp()

        XCTAssertTrue(reset.isHittable)
        XCTAssertLessThanOrEqual(reset.frame.maxY, app.frame.maxY)
        XCTAssertLessThanOrEqual(app.frame.maxY - reset.frame.maxY, 16)
        reset.tap()
        XCTAssertFalse(reset.exists)
    }

    @MainActor func testReadPrivacyPolicyFromSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.openWorkoutSettings()
        let privacy = app.buttons["settings.privacy"]
        reveal(privacy, app)
        privacy.tap()
        header(app, title: "Privacy Policy")
        let link = app.descendants(matching: .any).matching(identifier: "settings.privacy.policy").firstMatch
        reveal(link, app)
        XCTAssertEqual(link.label, "Full privacy policy")
        close(app, title: "Privacy Policy")
        header(app, title: "Settings")
    }

    @MainActor func testCompactHomeAndHistoryFilters() {
        continueAfterFailure = false
        for english in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", english ? "(en)" : "(zh-Hans)", "-AppleLocale", english ? "en_US" : "zh_CN"]
            app.launch()
            XCTAssertTrue(app.buttons["workout.start.bench_press"].waitForExistence(timeout: 10))
            XCTAssertLessThanOrEqual(app.buttons["workout.start.bench_press"].frame.minY, 86)
            shot(app, english ? "compact-home-en" : "compact-home-zh")
            app.buttons[english ? "History" : "历史"].tap()
            let exercise = app.buttons["history.exercise-filter"]
            let week = app.buttons["history.week-filter"]
            XCTAssertTrue(week.waitForExistence(timeout: 5))
            XCTAssertEqual(exercise.frame.midY, week.frame.midY, accuracy: 1)
            XCTAssertLessThanOrEqual(exercise.frame.maxX, week.frame.minX)
            XCTAssertGreaterThanOrEqual(exercise.frame.height, 44)
            XCTAssertGreaterThanOrEqual(week.frame.height, 44)
            XCTAssertEqual(exercise.label, english ? "All exercises" : "全部动作")
            let originalRange = week.value as? String
            shot(app, english ? "compact-history-en" : "compact-history-zh")
            week.tap()
            let month = app.buttons["history.range.month"]
            XCTAssertTrue(month.waitForExistence(timeout: 5))
            XCTAssertGreaterThanOrEqual(month.frame.height, 44)
            shot(app, english ? "compact-range-selector-en" : "compact-range-selector-zh")
            month.tap()
            XCTAssertTrue(week.waitForExistence(timeout: 5))
            XCTAssertNotEqual(week.value as? String, originalRange)
            week.tap()
            let all = app.buttons["history.range.all"]
            reveal(all, app); all.tap()
            let records = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "feedback.history."))
            let trendChart = app.descendants(matching: .any).matching(identifier: "history.trend.chart").firstMatch
            XCTAssertTrue(trendChart.waitForExistence(timeout: 5))
            XCTAssertGreaterThanOrEqual(trendChart.frame.minY, exercise.frame.maxY)
            reveal(records.firstMatch, app)
            XCTAssertTrue(records.firstMatch.exists, "Uses history copied into isolated preview storage")
            shot(app, english ? "plain-real-history-en" : "plain-real-history-zh")
            reveal(exercise, app)
            exercise.tap()
            let curl = app.buttons["history.exercise.bicep_curl"]
            reveal(curl, app); curl.tap()
            XCTAssertTrue(week.waitForExistence(timeout: 5))
            XCTAssertEqual(exercise.frame.midY, week.frame.midY, accuracy: 1)
            XCTAssertLessThanOrEqual(exercise.frame.maxX, week.frame.minX)
            shot(app, english ? "compact-history-long-exercise-en" : "compact-history-long-exercise-zh")
            app.terminate()
        }
    }

    @MainActor func testCompactEnglishHeadings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["History"].waitForExistence(timeout: 12))
        app.buttons["History"].tap()
        app.buttons["history.exercise-filter"].tap()
        header(app, title: "Exercise")
        shot(app, "compact-exercise-heading-en")
        close(app, title: "Exercise")
        close(app, title: "History")
        app.openWorkoutSettings()
        let weight = app.buttons["settings.barbell-weight"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5)); weight.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND value == %@", "weight-input-back", "Barbell weight")).firstMatch.waitForExistence(timeout: 5))
        shot(app, "compact-weight-heading-en")
        app.buttons["weight-input-back"].tap()
        close(app, title: "Settings")
    }

    @MainActor func testWeightFormVisibleControls() {
        continueAfterFailure = false
        addUIInterruptionMonitor(withDescription: "Health access on a fresh Watch installation") { alert in
            let sheet = alert.navigationBars["NanoHealthPrivacyAlertBundle.InitialView"]
            guard sheet.exists, sheet.buttons.firstMatch.exists else { return false }
            sheet.buttons.firstMatch.tap()
            return true
        }
        for english in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", english ? "(en)" : "(zh-Hans)", "-AppleLocale", english ? "en_US" : "zh_CN"]
            app.launch()
            app.openWorkoutSettings()
            let weight = app.buttons["settings.barbell-weight"]
            XCTAssertTrue(weight.waitForExistence(timeout: 5)); weight.tap()
            let save = app.buttons["weight-input-save"]
            let plus = app.buttons["weight-step-plus"]
            let minus = app.buttons["weight-step-minus"]
            XCTAssertTrue(save.waitForExistence(timeout: 5))
            XCTAssertTrue(plus.isHittable); XCTAssertTrue(minus.isHittable)
            XCTAssertLessThanOrEqual(plus.frame.maxY, save.frame.minY)
            XCTAssertLessThanOrEqual(minus.frame.maxY, save.frame.minY)
            XCTAssertLessThanOrEqual(save.frame.maxY, app.frame.maxY)
            shot(app, english ? "all-weight-form-en" : "all-weight-form-zh-Hans")
            app.buttons["weight-input-back"].tap()
            let dumbbell = app.buttons["settings.dumbbell-weight"]
            XCTAssertTrue(dumbbell.waitForExistence(timeout: 5)); dumbbell.tap()
            XCTAssertTrue(app.buttons["weight-step-plus"].label.contains(english ? "Increase" : "增加"))
            XCTAssertTrue(app.buttons["weight-step-plus"].value as? String == (english ? "0.5 kg" : "0.5 公斤"))
            app.buttons["weight-input-back"].tap()
            shot(app, english ? "all-final-settings-en" : "all-final-settings-zh-Hans")
            close(app, title: english ? "Settings" : "设置")
            app.terminate()
        }
    }

    @MainActor private func visit(english: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        let language = english ? "en" : "zh-Hans"
        app.launchArguments = ["-AppleLanguages", "(" + language + ")", "-AppleLocale", english ? "en_US" : "zh_CN"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["workout.filter"].firstMatch.waitForExistence(timeout: 12))
        app.buttons[english ? "History" : "历史"].tap()
        header(app, title: english ? "History" : "历史")
        shot(app, "all-history-" + language)
        app.buttons["history.exercise-filter"].tap()
        header(app, title: english ? "Exercise" : "选择动作")
        shot(app, "all-history-picker-" + language)
        let squat = app.buttons["history.exercise.squat"]
        reveal(squat, app); squat.tap()
        close(app, title: english ? "History" : "历史")
        app.openWorkoutSettings()
        header(app, title: english ? "Settings" : "设置")
        XCTAssertFalse(app.buttons["settings.save"].exists, "Unchanged settings do not reserve a save bar")
        shot(app, "all-settings-" + language)
        let guide = app.buttons["settings.healthGuide"]
        reveal(guide, app); guide.tap()
        header(app, title: english ? "Health Access" : "健康权限")
        shot(app, "all-health-guide-" + language)
        close(app, title: english ? "Health Access" : "健康权限")
        header(app, title: english ? "Settings" : "设置")
        let help = app.buttons["settings.help"]
        reveal(help, app); help.tap()
        XCTAssertTrue(back(app).waitForExistence(timeout: 5))
        shot(app, "all-help-" + language)
        for text in [english ? "Tap an exercise on the home screen." : "在首页点选动作",
                     english ? "Tap Finish to save." : "点「结束」保存",
                     english ? "Start dumbbell lateral raise with PowerReps" : "用健身计数器开始哑铃侧平举"] {
            let tip = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            reveal(tip, app)
            XCTAssertTrue(tip.isHittable)
        }
        shot(app, "all-help-bottom-" + language)
        close(app, title: english ? "Help" : "使用帮助")
        #if DEBUG
        let advanced = app.buttons["settings.advanced"]
        reveal(advanced, app); advanced.tap()
        XCTAssertTrue(back(app).waitForExistence(timeout: 5))
        shot(app, "all-advanced-" + language)
        app.buttons["settings.capture"].tap()
        // The unsigned native preview truthfully reports unavailable HealthKit.
        // Inspect and dismiss that real system alert before operating the page.
        let permission = app.buttons[english ? "Got It" : "知道了"]
        if permission.waitForExistence(timeout: 4) {
            shot(app, "all-capture-permission-" + language)
            permission.tap()
        }
        XCTAssertTrue(app.buttons["capture.exercise"].waitForExistence(timeout: 5))
        shot(app, "all-capture-" + language)
        app.buttons["capture.exercise"].tap()
        XCTAssertTrue(back(app).waitForExistence(timeout: 5))
        shot(app, "all-capture-picker-" + language)
        app.swipeUp(); app.swipeUp()
        shot(app, "all-capture-picker-bottom-" + language)
        close(app, title: english ? "Exercise" : "选择动作")
        header(app, title: english ? "Capture" : "采集")
        let notes = app.buttons["capture.notes"]
        reveal(notes, app); notes.tap()
        XCTAssertTrue(back(app).waitForExistence(timeout: 5))
        shot(app, "all-capture-notes-" + language)
        close(app, title: english ? "Notes" : "备注")
        close(app, title: english ? "Capture" : "采集")
        close(app, title: english ? "Advanced" : "高级")
        #else
        XCTAssertFalse(app.buttons["settings.advanced"].exists)
        #endif
        let version = app.descendants(matching: .any).matching(identifier: "settings.version").firstMatch
        reveal(version, app)
        shot(app, "all-settings-bottom-" + language)
        let reminder = app.switches[english ? "Daily reminder" : "每日提醒"].firstMatch
        reveal(reminder, app); reminder.tap()
        let save = app.buttons["settings.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isHittable, "Changed settings expose a reachable save action")
        XCTAssertGreaterThanOrEqual(save.frame.height, 44)
        shot(app, "all-settings-edited-" + language)
        close(app, title: english ? "Settings" : "设置") // no settings or training data changes
        app.openWorkoutSettings()
        XCTAssertFalse(app.buttons["settings.save"].exists, "Cancel leaves settings unchanged")
        close(app, title: english ? "Settings" : "设置")
    }

    @MainActor private func back(_ app: XCUIApplication) -> XCUIElement {
        let query = app.buttons.matching(identifier: "watch.back")
        return query.allElementsBoundByIndex.last(where: { $0.isHittable }) ?? query.element(boundBy: 0)
    }
    @MainActor private func close(_ app: XCUIApplication, title: String) {
        let button = app.buttons.matching(NSPredicate(format: "identifier == %@ AND value == %@", "watch.back", title)).element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }
    @MainActor private func header(_ app: XCUIApplication, title: String) {
        let button = app.buttons.matching(NSPredicate(format: "identifier == %@ AND value == %@", "watch.back", title)).element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertEqual(button.value as? String, title)
        XCTAssertLessThan(button.frame.minY, 20)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
    }
    @MainActor private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<24 {
            let save = app.buttons["settings.save"]
            let bottom = save.exists && save.isHittable ? save.frame.minY - 3 : app.frame.maxY - 4
            if element.exists, element.isHittable, element.frame.minY >= 44, element.frame.maxY <= bottom { return }
            let down = element.exists && element.frame.minY < 44
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: down ? 0.33 : 0.55))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: down ? 0.55 : 0.33))
            from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        shot(app, "unreachable-page-control")
        XCTAssertTrue(element.exists)
        XCTAssertTrue(element.isHittable)
    }
    @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name; screenshot.lifetime = .keepAlways; add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-AX"; tree.lifetime = .keepAlways; add(tree)
    }
}

extension XCUIApplication {
    @MainActor func openWorkoutSettings() {
        let filter = buttons["workout.filter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        filter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let settings = buttons["workout.filter.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
    }
}
