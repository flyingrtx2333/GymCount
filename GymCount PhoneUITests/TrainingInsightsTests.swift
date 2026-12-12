import XCTest

// Uses the original 82-record local snapshot, copied into isolated storage
// before launch. No generated workouts or manufactured set data are used.
final class TrainingInsightsTests: XCTestCase {
    @MainActor private func launch(english: Bool = false, dark: Bool = false, large: Bool = false, reset: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=insights-real82",
                               "-AppleLanguages", english ? "(en)" : "(zh-Hans)", "-AppleLocale", english ? "en_US" : "zh_CN",
                               "-records.appearance", dark ? "dark" : "light"]
        if reset { app.launchArguments.append("--reset-record-view-preferences") }
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-UIAccessibilityReduceMotionEnabled", "YES"] }
        app.launch()
        XCTAssertTrue(app.recordTab(3).waitForExistence(timeout: 15))
        app.recordTab(3).tap()
        XCTAssertTrue(element("trend-summary-value", app).waitForExistence(timeout: 8))
        return app
    }

    @MainActor private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor private func reveal(_ item: XCUIElement, _ app: XCUIApplication, fromBelow: Bool = false) {
        for _ in 0..<18 {
            let lower = app.recordTab(1).frame.minY - 8
            let upper: CGFloat = 120
            let exists = item.exists
            let frame = exists ? item.frame : .zero
            if exists, item.isHittable, frame.minY >= upper, frame.maxY <= lower { return }
            let down = fromBelow || (exists && frame.minY < upper)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: down ? 0.32 : 0.77))
            // Tall sections on a small phone can jump from below the tab bar to above
            // the header in one full swipe. Move only the remaining distance into view.
            let remaining = down ? upper - frame.minY : frame.maxY - lower
            let fullStep = app.frame.height * 0.45
            let distance = exists && !fromBelow ? min(fullStep, max(48, remaining + 16)) : fullStep
            let end = start.withOffset(CGVector(dx: 0, dy: down ? distance : -distance))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(item.isHittable, "The control must be reachable")
        XCTAssertLessThanOrEqual(item.frame.maxY, app.recordTab(1).frame.minY - 4, "The bottom bar must not cover the control")
    }

    @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
        // Native page transitions last 0.32 seconds; capture the settled layout.
        Thread.sleep(forTimeInterval: 0.5)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-AX"; tree.lifetime = .keepAlways; add(tree)
    }

    @MainActor private func assertValue(_ id: String, _ expected: String, _ app: XCUIApplication) {
        let item = element(id, app)
        XCTAssertTrue(item.exists)
        XCTAssertEqual(item.value as? String, expected)
    }

    @MainActor private func assertHeader(_ app: XCUIApplication, inline: Bool) {
        let title = element("trend-heading", app)
        let menu = app.buttons["trend-metric"]
        XCTAssertTrue(title.isHittable && menu.isHittable)
        XCTAssertEqual(title.frame.minX, 16, accuracy: 2)
        XCTAssertEqual(app.buttons["trend-period-filter"].frame.maxX, app.frame.maxX - 16, accuracy: 2)
        XCTAssertGreaterThanOrEqual(menu.frame.height, 44)
        if inline {
            XCTAssertEqual(title.frame.midY, menu.frame.midY, accuracy: 2)
            XCTAssertLessThan(title.frame.maxX, menu.frame.minX)
        }
    }

    @MainActor func testMuscleProfileKeepsSelectionAndVolume() {
        let app = launch()
        let model = element("trend-muscle-model", app)
        reveal(model, app)
        let start = model.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.54))
        let end = start.withOffset(CGVector(dx: 0.305 * model.frame.width, dy: 0))
        start.press(forDuration: 0.12, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.18)
        XCTAssertEqual(model.value as? String, "侧面")
        let shoulder = model.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.224))
        shoulder.tap()
        let progress = app.buttons["trend-muscle-detail"]
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        XCTAssertTrue(progress.label.contains("三角肌中束"), progress.label)
        XCTAssertTrue(progress.label.contains("近7天"), progress.label)
        XCTAssertTrue(progress.label.contains("主练 0 组"), progress.label)
        shot(app, "muscle-profile-selection")
        app.buttons["trend-muscle-expand"].tap()
        let enlarged = app.scrollViews["trend-muscle-inspector"].descendants(matching: .any)
            .matching(identifier: "trend-muscle-model").firstMatch
        XCTAssertTrue(enlarged.waitForExistence(timeout: 4))
        XCTAssertEqual(enlarged.value as? String, "侧面")
        shot(app, "muscle-profile-expanded")
        app.buttons["trend-muscle-close"].tap()
        XCTAssertTrue(model.waitForExistence(timeout: 4))
        XCTAssertEqual(model.value as? String, "侧面")
        let group = app.buttons["trend-muscle-shoulders"]
        XCTAssertFalse(group.exists)
        reveal(model, app)
        shoulder.tap()
        XCTAssertTrue(progress.waitForNonExistence(timeout: 3))
        reveal(group, app)
        XCTAssertFalse(group.isSelected)
    }

    @MainActor func testCompactHeaderAndExerciseSelection() {
        let app = launch(dark: true)
        assertHeader(app, inline: true)
        shot(app, "trend-header-inline-dark")
        let titleX = element("trend-heading", app).frame.minX
        let right = app.buttons["trend-metric"].frame.maxX
        for exercise in ["卧推", "深蹲", "全部动作"] {
            app.applyExerciseFilter(exercise, in: "trend")
            assertHeader(app, inline: true)
            XCTAssertEqual(element("trend-heading", app).frame.minX, titleX, accuracy: 1)
            XCTAssertEqual(app.buttons["trend-metric"].frame.maxX, right, accuracy: 1)
            shot(app, "trend-header-selected-" + exercise)
        }
        app.buttons["trend-period-filter"].tap(); app.buttons["近30天"].tap()
        assertHeader(app, inline: true)
        XCTAssertTrue((app.buttons["trend-period-filter"].value as? String ?? "").contains("30"))
        shot(app, "trend-header-30days")
    }

    @MainActor func testHeaderEnglishAndLargeType() {
        var app = launch(english: true)
        assertHeader(app, inline: true)
        app.applyExerciseFilter("Bench Press", in: "trend")
        assertHeader(app, inline: true)
        shot(app, "trend-header-compact-english")
        app.buttons["trend-period-filter"].tap(); app.buttons["Custom dates"].tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(element("trend-custom-range", app).waitForExistence(timeout: 5))
        assertHeader(app, inline: true)
        shot(app, "trend-header-custom-range-english")
        app.terminate()
        app = launch(english: true, large: true)
        assertHeader(app, inline: false)
        app.applyExerciseFilter("Bench Press", in: "trend")
        assertHeader(app, inline: false)
        shot(app, "trend-header-accessibility-english")
    }

    @MainActor private func assertRootTitles(_ app: XCUIApplication, prefix: String, large: Bool = false) {
        var reference: CGRect?
        for (tab, title) in [(1, "records-heading"), (3, "trend-heading"), (2, "settings-heading")] {
            app.buttons["tab-\(tab)"].tap()
            let heading = app.staticTexts[title]
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertTrue(heading.isHittable)
            XCTAssertEqual(heading.frame.minX, 16, accuracy: 1)
            XCTAssertLessThanOrEqual(heading.frame.maxX, app.frame.maxX - 16)
            if let reference {
                XCTAssertEqual(heading.frame.minY, reference.minY, accuracy: 1)
                if !large { XCTAssertEqual(heading.frame.height, reference.height, accuracy: 1) }
            } else { reference = heading.frame }
            shot(app, prefix + "-" + title)
        }
    }

    @MainActor func testUnifiedPageHeadersAndNavigation() {
        let app = launch(dark: true)
        assertRootTitles(app, prefix: "unified-dark")
        let help = app.buttons["使用帮助"]
        reveal(help, app); help.tap()
        XCTAssertTrue(app.navigationBars["使用帮助"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["settings-heading"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["设置"].exists)
        let sync = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "手表同步", "history-sync-workouts")).firstMatch
        reveal(sync, app, fromBelow: true); sync.tap()
        XCTAssertTrue(app.buttons["sync-now"].waitForExistence(timeout: 5))
        app.buttons["sync-close"].tap()
        XCTAssertTrue(app.staticTexts["settings-heading"].waitForExistence(timeout: 5))
        app.recordTab(1).tap()
        app.buttons["record-more-menu"].tap(); app.buttons["record-select"].tap(); app.buttons["record-select"].tap()
        XCTAssertTrue(app.buttons["add-record"].isHittable)
        app.buttons["add-record"].tap()
        XCTAssertTrue(app.navigationBars["补记训练"].waitForExistence(timeout: 5))
        app.buttons["取消"].tap()
        XCTAssertTrue(app.staticTexts["records-heading"].waitForExistence(timeout: 5))
    }

    @MainActor func testUnifiedPageHeadersEnglishAndAccessibility() {
        var app = launch(english: true)
        assertRootTitles(app, prefix: "unified-compact-english")
        app.terminate()
        app = launch(english: true, large: true)
        assertRootTitles(app, prefix: "unified-accessibility-english", large: true)
        let help = app.buttons["Help"]
        reveal(help, app); help.tap()
        XCTAssertTrue(app.navigationBars["Help"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["settings-heading"].waitForExistence(timeout: 5))
    }

    @MainActor func testVisualSystemContentAndEditor() {
        let app = launch()
        let missing = element("trend-empty", app)
        reveal(missing, app)
        XCTAssertLessThanOrEqual(missing.frame.height, 88, "A missing local measurement must remain compact")
        shot(app, "system-trends-compact-state-light")
        app.recordTab(1).tap()
        shot(app, "system-records-light")
        app.buttons["history-record"].firstMatch.tap()
        XCTAssertTrue(element("record-total-reps", app).waitForExistence(timeout: 5))
        shot(app, "system-detail-metric-units-light")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["add-record"].tap()
        let save = app.buttons["save-record"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(save.frame.height, 44)
        shot(app, "system-editor-light")
        app.textFields.firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isHittable)
        shot(app, "system-editor-keyboard-light")
        app.buttons["取消"].tap()
        XCTAssertTrue(app.staticTexts["records-heading"].waitForExistence(timeout: 5))
        app.recordTab(2).tap()
        shot(app, "system-settings-light")
        app.buttons["records-backup"].tap()
        XCTAssertTrue(app.buttons["保存"].waitForExistence(timeout: 10))
        shot(app, "system-native-file-export")
        if !app.buttons["取消"].exists && app.buttons["浏览"].exists { app.buttons["浏览"].tap() }
        XCTAssertTrue(app.buttons["取消"].waitForExistence(timeout: 10))
        app.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(app.buttons["records-backup"].waitForExistence(timeout: 10))
    }

    @MainActor func testAllActivityCalendarAndFilter() {
        let app = launch()
        XCTAssertFalse(element("training-overview", app).exists)
        assertValue("trend-summary-value", "—", app)
        app.buttons["trend-metric"].tap()
        app.buttons["trend-metric-reps"].tap()
        let heatmap = element("trend-training-heatmap", app)
        reveal(element("trend-training-calendar", app), app)
        XCTAssertTrue(heatmap.exists)
        shot(app, "insights-calendar-real")
        XCTAssertFalse(element("insights-exercise-squat", app).exists)
        app.applyExerciseFilter("深蹲", in: "trend")
        let overview = element("trend-summary-value", app)
        reveal(overview, app, fromBelow: true)
        assertValue("trend-summary-value", "0 次", app)
        XCTAssertTrue((app.buttons["trend-metric"].value as? String ?? "").contains("深蹲"))
        shot(app, "insights-squat-filter-linked")
        XCTAssertTrue(element("trend-empty", app).exists)
        shot(app, "insights-zero-rep-squat-distribution")
        app.terminate()
        let relaunched = launch(reset: false)
        XCTAssertTrue((relaunched.buttons["trend-metric"].value as? String ?? "").contains("全部动作"))
    }

    @MainActor func testDarkAndEnglishAccessibility() {
        var app = launch(dark: true)
        XCTAssertTrue(element("trend-chart", app).exists)
        shot(app, "insights-overview-dark")
        reveal(element("trend-training-calendar", app), app)
        shot(app, "insights-calendar-dark")
        app.terminate()
        app = launch(english: true, large: true)
        XCTAssertTrue(element("trend-chart", app).exists)
        shot(app, "insights-overview-english-accessibility")
        reveal(element("trend-training-calendar", app), app)
        shot(app, "insights-calendar-english-accessibility")
        app.buttons["trend-metric"].tap()
        app.buttons["trend-metric-weight"].tap()
        reveal(element("insights-exercise-bench_press", app), app)
        shot(app, "insights-exercises-english-accessibility")
        reveal(app.buttons["insights-weight-70"], app)
        app.buttons["insights-weight-70"].tap()
        XCTAssertTrue(app.buttons["insights-weight-70"].isSelected)
        shot(app, "insights-weight-english-accessibility")
    }

    @MainActor func testCompactWeightAndPeriod() {
        let app = launch(english: true)
        app.buttons["trend-metric"].tap(); app.buttons["trend-metric-weight"].tap()
        shot(app, "insights-overview-small-english")
        let weight = app.buttons["insights-weight-70"]
        reveal(weight, app)
        XCTAssertTrue((weight.value as? String ?? "").contains("73"))
        weight.tap()
        XCTAssertTrue(weight.isSelected)
        shot(app, "insights-weights-small-selected")
        let bench = app.buttons["insights-exercise-bench_press"]
        reveal(bench, app)
        bench.tap()
        XCTAssertTrue(bench.isSelected)
        app.applyExerciseFilter("Bench Press", in: "trend")
        XCTAssertFalse(bench.isSelected)
        app.buttons["trend-metric"].tap(); app.buttons["trend-metric-records"].tap()
        assertValue("trend-summary-value", "75 records", app)
        let period = app.buttons["trend-period-filter"]
        period.tap(); app.buttons["Last 30 days"].tap()
        // The fixture spans a full year. The rolling window is always a subset and may now be empty.
        let narrowed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", "75 records"),
                                                 object: element("trend-summary-value", app))
        XCTAssertEqual(XCTWaiter.wait(for: [narrowed], timeout: 5), .completed)
        app.buttons["trend-metric"].tap(); app.buttons["trend-metric-reps"].tap()
        XCTAssertEqual(period.value as? String, "Last 30 days")
        shot(app, "insights-small-filtered-period")
        period.tap(); app.buttons["All time"].tap()
        assertValue("trend-summary-value", "323 reps", app)
    }

    @MainActor func testFinalCalendarPresentation() {
        let app = launch()
        shot(app, "insights-final-overview-calendar-light")
        let calendar = element("trend-training-calendar", app)
        reveal(calendar, app)
        XCTAssertFalse(app.buttons["trend-heatmap-range"].exists)
        app.buttons["trend-period-filter"].tap()
        app.buttons["近7天"].tap()
        XCTAssertTrue(calendar.exists)
        shot(app, "insights-calendar-global-week")
        app.buttons["trend-metric"].tap()
        app.buttons["trend-clear-filters"].tap()
        XCTAssertTrue(element("trend-chart", app).exists)
    }

    @MainActor func testMuscleAndEquipmentFiltersAgreeWithRecordHistory() {
        let app = launch(dark: true)
        func applyTags(using button: XCUIElement) {
            button.tap()
            let choices = app.scrollViews["record-selection-content"]
            choices.buttons["exercise-filter-tags"].tap()
            let chest = choices.buttons["胸部"]
            let barbell = choices.buttons["杠铃"]
            chest.tap()
            barbell.tap()
            XCTAssertTrue(chest.isSelected && barbell.isSelected)
            XCTAssertTrue(choices.buttons["卧推"].exists)
            XCTAssertFalse(choices.buttons["深蹲"].exists)
            app.buttons["exercise-filter-apply"].tap()
        }
        app.recordTab(1).tap()
        applyTags(using: app.buttons["record-exercise-filter"])
        let listCount = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", "75 "),
                                                   object: app.buttons["record-more-menu"])
        XCTAssertEqual(XCTWaiter.wait(for: [listCount], timeout: 5), .completed)

        app.recordTab(3).tap()
        app.buttons["trend-metric"].tap()
        app.buttons["trend-metric-records"].tap()
        assertValue("trend-summary-value", "75 条", app)
        app.buttons["trend-metric"].tap()
        applyTags(using: app.buttons["trend-exercise-filter"])
        assertValue("trend-summary-value", "75 条", app)
    }

    @MainActor func testTrendFilterSwitching() {
        let app = launch(dark: true)
        let menu = app.buttons["trend-metric"]
        func change(_ metric: String) {
            menu.tap()
            app.buttons["trend-metric-" + metric].tap()
        }
        change("records")
        assertValue("trend-summary-value", "75 条", app)
        assertValue("insights-exercise-bench_press", "75 条 · 100%", app)
        XCTAssertFalse(app.buttons["insights-exercise-metric"].exists)
        XCTAssertFalse(app.buttons["trend-heatmap-range"].exists)
        change("reps")
        assertValue("trend-summary-value", "323 次", app)
        assertValue("insights-exercise-bench_press", "323 次 · 100%", app)
        change("weight")
        XCTAssertTrue((element("trend-summary-value", app).value as? String ?? "").contains("70"))
        change("active")
        assertValue("trend-summary-value", "—", app)
        change("records")
        app.applyExerciseFilter("卧推", in: "trend")
        assertValue("trend-summary-value", "75 条", app)
        app.buttons["trend-period-filter"].tap()
        app.buttons["近7天"].tap()
        XCTAssertTrue((app.buttons["trend-period-filter"].value as? String ?? "").contains("近7天"))
        XCTAssertFalse(element("insights-exercise-bench_press", app).exists)
        menu.tap()
        app.buttons["trend-clear-filters"].tap()
        assertValue("trend-summary-value", "75 条", app)
        shot(app, "global-trend-filter")
        menu.tap()
        shot(app, "global-filter-menu")
    }

    @MainActor func testMuscleMapUsesCompletedExercisesAndGlobalFilters() {
        let app = launch(dark: true)
        let map = element("trend-muscle-heatmap", app)
        reveal(map, app)
        for group in ["chest", "shoulders", "arms"] {
            assertValue("trend-muscle-" + group, "已训练", app)
        }
        for group in ["back", "legs"] {
            assertValue("trend-muscle-" + group, "未训练", app)
        }
        app.buttons["trend-metric"].tap()
        app.buttons["trend-metric-reps"].tap()
        reveal(map, app)
        assertValue("trend-muscle-chest", "323 次", app)
        shot(app, "muscle-map-bench")
        app.applyExerciseFilter("深蹲", in: "trend")
        reveal(map, app)
        // These four historical squat entries all have zero repetitions.
        for group in ["chest", "back", "shoulders", "arms", "legs"] {
            assertValue("trend-muscle-" + group, "未训练", app)
        }
    }

    @MainActor func testCanInspectAnIndividualPectoralAndRestoreTheAtlas() {
        let app = launch(dark: true)
        let chest = app.buttons["trend-muscle-chest"]
        reveal(chest, app)
        chest.tap()
        let expand = app.buttons["trend-muscle-expand"]
        reveal(expand, app)
        expand.tap()
        let picker = app.buttons["trend-muscle-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.label.contains("胸大肌胸肋部"))
        let isolate = app.buttons["trend-muscle-isolate"]
        isolate.tap()
        XCTAssertEqual(isolate.label, "显示全身")
        isolate.tap()
        XCTAssertEqual(isolate.label, "单看这块肌肉")
        app.buttons["trend-muscle-close"].tap()
        let card = app.buttons["trend-muscle-detail"]
        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertTrue(card.label.hasPrefix("胸大肌胸肋部"))
        XCTAssertFalse(chest.exists)
        reveal(card, app)
        card.tap()
        let close = app.buttons["trend-muscle-records-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        XCTAssertTrue(element("trend-muscle-entry", app).exists)
        close.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertFalse(chest.exists)
    }

    @MainActor func testMuscleSurfaceLandmarksAndKnees() {
        let app = launch()
        let model = element("trend-muscle-model", app)
        let detail = element("trend-muscle-detail", app)
        reveal(model, app)

        // Fractions of the standing figure's viewport height, independent
        // of the card width. These are samples inside the muscle silhouettes.
        func tap(_ x: CGFloat, _ y: CGFloat, _ title: String?) {
            let dx = 0.5 + x * model.frame.height / model.frame.width
            model.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: y)).tap()
            if let title {
                // The same detail element survives a change of selection.
                let selected = app.descendants(matching: .any).matching(identifier: "trend-muscle-detail")
                    .matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
                XCTAssertTrue(selected.waitForExistence(timeout: 2), "\(title) at \(x), \(y) returned \(detail.label)")
            } else {
                XCTAssertTrue(detail.waitForNonExistence(timeout: 2))
            }
        }
        tap(-0.048, 0.235, "胸大肌胸肋部")
        tap(0.023, 0.348, "腹直肌")
        tap(-0.059, 0.358, "腹外斜肌")
        shot(app, "muscle-landmarks-front")
        tap(0.097, 0.604, "股外侧肌")
        tap(-0.064, 0.596, "股直肌")
        tap(0.048, 0.654, "股内侧肌")
        tap(0.080, 0.711, nil) // patella

        app.buttons["trend-muscle-flip"].tap()
        XCTAssertEqual(model.value as? String, "背面")
        tap(-0.106, 0.218, "三角肌后束")
        tap(0.059, 0.303, "背阔肌")
        tap(-0.051, 0.483, "臀大肌")
        tap(0.094, 0.608, "股二头肌长头")
        tap(-0.057, 0.598, "半腱肌")
        tap(-0.076, 0.705, nil) // popliteal crease
        shot(app, "muscle-landmarks-back")
    }

    @MainActor func testDeepMuscleOpensInAtlas() {
        let app = launch()
        let model = element("trend-muscle-model", app)
        reveal(model, app)
        let expand = app.buttons["trend-muscle-expand"]
        expand.tap()
        let picker = app.buttons["trend-muscle-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let legs = app.buttons["腿部"].firstMatch
        XCTAssertTrue(legs.waitForExistence(timeout: 3))
        legs.tap()
        let deep = app.buttons["股中间肌"].firstMatch
        XCTAssertTrue(deep.waitForExistence(timeout: 3))
        deep.tap()
        let isolate = app.buttons["trend-muscle-isolate"]
        XCTAssertTrue(isolate.waitForExistence(timeout: 3))
        XCTAssertEqual(isolate.label, "显示全身")
        XCTAssertTrue(picker.label.contains("股中间肌"))
        let context = app.buttons["trend-muscle-context"]
        XCTAssertTrue(context.waitForExistence(timeout: 3))
        XCTAssertEqual(context.label, "单独查看")
        shot(app, "atlas-context")
        context.tap()
        XCTAssertEqual(context.label, "解剖定位")
        shot(app, "vastus-intermedius")
        context.tap()
        XCTAssertEqual(context.label, "单独查看")
        isolate.tap()
        XCTAssertTrue(picker.label.contains("选择肌肉"))
        XCTAssertFalse(isolate.exists)
        shot(app, "full-surface")
        app.buttons["trend-muscle-close"].tap()
    }

    @MainActor func testMuscleModelTurnsPicksAndScrolls() {
        let app = launch(dark: true)
        let model = element("trend-muscle-model", app)
        reveal(model, app)
        XCTAssertEqual(model.value as? String, "正面")
        XCTAssertTrue(app.staticTexts["肌群热力图"].exists)
        XCTAssertFalse(app.buttons["trend-muscle-turn"].exists)
        let flip = app.buttons["trend-muscle-flip"]
        XCTAssertTrue(flip.isHittable)
        flip.tap()
        XCTAssertEqual(model.value as? String, "背面")
        flip.tap()
        XCTAssertEqual(model.value as? String, "正面")
        let expand = app.buttons["trend-muscle-expand"]
        XCTAssertTrue(expand.isHittable)
        XCTAssertEqual(expand.frame.minY, model.frame.minY, accuracy: 1)
        XCTAssertEqual(expand.frame.maxX, model.frame.maxX, accuracy: 1)
        let chest = app.buttons["trend-muscle-chest"]
        chest.tap()
        XCTAssertFalse(chest.exists)
        XCTAssertTrue(app.buttons["trend-muscle-detail"].exists)
        app.buttons["trend-muscle-clear"].tap()
        XCTAssertFalse(app.buttons["trend-muscle-detail"].exists)
        XCTAssertTrue(chest.exists)
        let middle = model.coordinate(withNormalizedOffset: CGVector(dx: 0.46, dy: 0.245))
        middle.tap()
        XCTAssertTrue(element("trend-muscle-detail", app).exists)
        let left = model.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.46))
        let right = model.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.46))
        left.press(forDuration: 0.1, thenDragTo: right)
        XCTAssertEqual(model.value as? String, "背面")
        model.pinch(withScale: 1.7, velocity: 1.3)
        XCTAssertTrue((model.value as? String)?.contains("×") == true)
        let inlineHeight = model.frame.height
        expand.tap()
        let close = app.buttons["trend-muscle-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        let largeModel = app.scrollViews["trend-muscle-inspector"].descendants(matching: .any)
            .matching(identifier: "trend-muscle-model").firstMatch
        XCTAssertGreaterThan(largeModel.frame.height, inlineHeight + 60)
        XCTAssertEqual(largeModel.value as? String, "背面")
        app.navigationBars.buttons["trend-muscle-turn"].tap()
        XCTAssertEqual(largeModel.value as? String, "正面")
        close.tap()
        XCTAssertFalse(close.exists)
        XCTAssertEqual(model.value as? String, "正面")
        let startY = model.frame.midY
        model.swipeUp()
        XCTAssertTrue(!model.exists || model.frame.midY < startY - 20)
    }

    @MainActor func testTrendChartEdgeTapsToggleSelection() {
        let app = launch(dark: true)
        app.buttons["trend-period-filter"].tap()
        app.buttons["近7天"].tap()
        let chart = element("trend-chart", app)
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["trend-toggle-chart"].exists)
        let clear = app.buttons["trend-clear-selection"]
        let chartTop = chart.frame.minY
        let date = app.staticTexts["trend-selected-date"]
        for x: CGFloat in [0.08, 0.98] {
            let edge = chart.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
            edge.tap()
            XCTAssertTrue(clear.waitForExistence(timeout: 3))
            XCTAssertEqual(chart.frame.minY, chartTop, accuracy: 1)
            XCTAssertTrue(date.isHittable)
            XCTAssertTrue(date.label.contains(where: \.isNumber))
            XCTAssertGreaterThan(date.frame.width, 24)
            XCTAssertLessThanOrEqual(date.frame.maxX, clear.frame.minX)
            edge.tap()
            XCTAssertFalse(date.exists)
            XCTAssertFalse(clear.exists)
            XCTAssertEqual(chart.frame.minY, chartTop, accuracy: 1)
        }
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(clear.waitForExistence(timeout: 3))
        clear.tap()
        XCTAssertFalse(clear.exists)
        XCTAssertEqual(chart.frame.minY, chartTop, accuracy: 1)
    }

    @MainActor func testTapDayFiltersDetailsAndTapAgainRestoresThem() throws {
        let app = launch(dark: true)
        let menu = app.buttons["trend-metric"]
        menu.tap()
        app.buttons["trend-metric-records"].tap()
        let chart = element("trend-chart", app)
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        for _ in 0..<35 {
            if (chart.value as? String ?? "").hasPrefix("2025年10月13日") { break }
            chart.swipeRight(velocity: .fast)
        }
        XCTAssertTrue((chart.value as? String ?? "").hasPrefix("2025年10月13日"))
        func tapSlot(_ index: Int) {
            // Swift Charts can scroll its 12 pt leading padding offscreen
            // after selection. Locate the bar in the chart's content view.
            let content = chart.children(matching: .any).firstMatch
            let offset = content.frame.minX - chart.frame.minX
            let inset = min(12, max(0, 12 + offset))
            let slotWidth = chart.frame.width / 30
            let x = inset + (CGFloat(index) + 0.5) * slotWidth
            chart.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: x, dy: chart.frame.height / 2)).tap()
        }
        let calendar = element("trend-training-heatmap", app)
        let calendarDay = try XCTUnwrap(calendar.value as? String)
        XCTAssertFalse(calendarDay.isEmpty)
        tapSlot(0)
        assertValue("trend-open-day", "1 条", app)
        assertValue("insights-exercise-bench_press", "1 条 · 100%", app)
        assertValue("insights-weight-50", "1 条", app)
        let bench = app.buttons["insights-exercise-bench_press"]
        bench.tap()
        XCTAssertTrue(bench.isSelected)
        assertValue("trend-open-day", "1 条", app)
        XCTAssertEqual(calendar.value as? String, calendarDay)
        tapSlot(0)
        XCTAssertFalse(bench.isSelected)
        XCTAssertTrue(element("trend-summary-value", app).waitForExistence(timeout: 3))
        assertValue("trend-summary-value", "75 条", app)
        assertValue("insights-exercise-bench_press", "75 条 · 100%", app)
        tapSlot(0)
        tapSlot(1)
        assertValue("trend-open-day", "15 条", app)
        assertValue("insights-exercise-bench_press", "15 条 · 100%", app)
        // The adaptive muscle grid is lazy. Bring the actual controls into
        // view before inspecting them, then return to the same chart slot.
        reveal(app.buttons["trend-muscle-legs"], app)
        // One of the sixteen bench records has no completed repetitions.
        assertValue("trend-muscle-chest", "15 条", app)
        assertValue("trend-muscle-legs", "未训练", app)
        shot(app, "trend-selected-day")
        reveal(chart, app, fromBelow: true)
        tapSlot(5)
        assertValue("trend-summary-value", "0 条", app)
        reveal(app.buttons["trend-muscle-chest"], app)
        assertValue("trend-muscle-chest", "未训练", app)
        reveal(chart, app, fromBelow: true)
        XCTAssertFalse(element("insights-exercise-bench_press", app).exists)
        XCTAssertFalse(element("insights-weight-50", app).exists)
        XCTAssertEqual(calendar.value as? String, calendarDay)
        tapSlot(5)
        XCTAssertEqual(calendar.value as? String, calendarDay)
        XCTAssertFalse(app.buttons["trend-clear-selection"].exists)
        assertValue("trend-summary-value", "75 条", app)
        assertValue("insights-exercise-bench_press", "75 条 · 100%", app)
    }

    @MainActor func testDailyChartPanAndScrollToBottom() {
        let app = launch(dark: true)
        let menu = app.buttons["trend-metric"]
        menu.tap(); app.buttons["trend-metric-reps"].tap()
        menu.tap(); app.buttons["trend-grouping"].tap(); app.buttons["trend-granularity-day"].tap()
        let chart = element("trend-chart", app)
        reveal(chart, app)
        shot(app, "repair-daily-reps-latest-dark")
        let range = chart.value as? String
        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertNotEqual(chart.value as? String, range, "A daily chart spanning a year must pan instead of squeezing every day into one pixel")
        shot(app, "repair-daily-reps-panned-dark")
        let beforeY = chart.frame.minY
        let center = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let up = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: chart.frame.midX, dy: chart.frame.midY - 130))
        center.press(forDuration: 0.05, thenDragTo: up, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertLessThan(chart.frame.minY, beforeY - 40, "A vertical swipe starting on the chart must scroll the page")
        let footer = element("trend-breakdown-disclosure", app)
        reveal(footer, app); footer.tap()
        for _ in 0..<8 { app.swipeUp() }
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "trend-breakdown-")).allElementsBoundByIndex
        let lastID = rows.filter { $0.identifier != "trend-breakdown-disclosure" }.last!.identifier
        shot(app, "repair-trends-last-row-reachable")
        let last = app.buttons.matching(identifier: lastID).firstMatch
        XCTAssertTrue(last.isHittable)
        XCTAssertGreaterThanOrEqual(last.frame.minY, 120)
        XCTAssertLessThanOrEqual(last.frame.maxY, app.recordTab(1).frame.minY - 4)
        last.tap()
        XCTAssertTrue(app.buttons["history-record"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.recordTab(1).isSelected, "The oldest summary must open its actual records")
        shot(app, "repair-trends-oldest-day-opened")
    }

    @MainActor func testStableChartHeightWithRealSyncedHistory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=sync-repair-real127",
            "--reset-record-view-preferences", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
            "-records.appearance", "dark"]
        app.launch()
        XCTAssertTrue(app.recordTab(3).waitForExistence(timeout: 15))
        app.recordTab(3).tap()
        let menu = app.buttons["trend-metric"]
        menu.tap(); app.buttons["trend-metric-active"].tap()
        let chart = element("trend-chart", app)
        XCTAssertTrue(chart.waitForExistence(timeout: 5), "Install actual history with known training durations")
        reveal(chart, app)
        let expected = chart.frame.height
        XCTAssertEqual(expected, 156, accuracy: 1)
        for grouping in ["month", "week", "day"] {
            reveal(menu, app); menu.tap(); app.buttons["trend-grouping"].tap(); app.buttons["trend-granularity-" + grouping].tap()
            reveal(chart, app)
            XCTAssertEqual(chart.frame.height, expected, accuracy: 1, "Data aggregation changed chart height")
            shot(app, "stable-duration-chart-" + grouping)
        }
        for exercise in ["卧推", "深蹲", "全部动作"] {
            app.applyExerciseFilter(exercise, in: "trend")
            reveal(chart, app)
            XCTAssertEqual(chart.frame.height, expected, accuracy: 1, "Exercise data changed chart height")
        }
        let range = chart.value as? String
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).press(forDuration: 0.05,
            thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
            withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertNotEqual(chart.value as? String, range)
        XCTAssertEqual(chart.frame.height, expected, accuracy: 1)
        shot(app, "stable-duration-chart-panned")
    }
}
