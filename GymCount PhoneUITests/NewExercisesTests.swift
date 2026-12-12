import XCTest

// Exercises the actual editor and persisted records. It does not inject motion
// or treat manually entered software-test records as counting accuracy data.
final class NewExercisesTests: XCTestCase {
    @MainActor func testChineseNewMovements() { check(english: false) }
    @MainActor func testEnglishLargeNewMovements() { check(english: true) }

    @MainActor func testBodyweightSetsSaveWithoutLoad() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=" + UUID().uuidString,
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchOnRecords()
        let add = app.buttons["add-record"]
        XCTAssertTrue(add.waitForExistence(timeout: 12))
        add.tap()
        for (index, movement) in ["卷腹", "俄罗斯转体"].enumerated() {
            if index > 0 {
                app.buttons["add-record-set"].tap()
                let done = app.buttons["完成"].firstMatch
                if done.exists && done.isHittable { done.tap() }
            }
            let picker = app.buttons["record-set-exercise-\(index)"]
            reveal(picker, in: app)
            picker.tap()
            choose(movement, in: app)
            XCTAssertEqual(picker.value as? String, movement)
            XCTAssertFalse(app.textFields["record-set-\(index + 1)-weight-field"].exists)
            let reps = app.textFields["record-set-\(index + 1)-reps-field"]
            reveal(reps, in: app)
            fill(reps, with: index == 0 ? "12" : "10")
            let done = app.buttons["完成"].firstMatch
            if done.exists && done.isHittable { done.tap() }
        }
        capture(app, "bodyweight-sets")
        let save = app.buttons["save-record"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let record = app.buttons["history-record"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 8))
        XCTAssertTrue(record.label.contains("22"))
        XCTAssertFalse(record.label.contains("公斤"))
        record.tap()
        let total = app.descendants(matching: .any)["record-total-reps"].firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        capture(app, "bodyweight-detail")
    }

    @MainActor func testEquipmentWeightAcrossExercisePickers() {
        continueAfterFailure = false
        for largeText in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=" + UUID().uuidString,
                                   "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
            if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
            app.launchOnRecords()
            let add = app.buttons["add-record"]
            XCTAssertTrue(add.waitForExistence(timeout: 12))
            add.tap()
            let picker = app.buttons["record-set-exercise-0"]
            reveal(picker, in: app)
            XCTAssertEqual(picker.value as? String, "卧推")
            let weight = app.textFields["record-set-1-weight-field"]
            reveal(weight, in: app)
            fill(weight, with: "70")
            let done = app.buttons["完成"].firstMatch
            if done.exists && done.isHittable { done.tap() }
            reveal(picker, in: app)
            picker.tap()
            choose("哑铃弯举", in: app)
            XCTAssertEqual(picker.value as? String, "哑铃弯举")
            reveal(weight, in: app)
            XCTAssertTrue(["", "—"].contains(weight.value as? String ?? ""))
            app.terminate()
        }
    }

    @MainActor func testFilterPanelDraftAndApply() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=" + UUID().uuidString,
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-records.appearance", "dark"]
        app.launchOnRecords()
        let opener = app.buttons["record-exercise-filter"]
        XCTAssertTrue(opener.waitForExistence(timeout: 12))
        opener.tap()
        let apply = app.buttons["exercise-filter-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        app.buttons["exercise-filter-tags"].tap()
        choose("肩膀", in: app)
        choose("杠铃", in: app)
        XCTAssertTrue(app.buttons["肩膀"].isSelected)
        XCTAssertTrue(app.buttons["杠铃"].isSelected)
        capture(app, "filter-panel-selected")
        apply.tap()
        XCTAssertEqual(opener.value as? String, "肩膀 · 杠铃")

        opener.tap()
        app.buttons["exercise-filter-tags"].tap()
        choose("背部", in: app)
        XCTAssertTrue(app.buttons["肩膀"].isSelected)
        XCTAssertTrue(app.buttons["背部"].isSelected)
        app.buttons["取消"].tap()
        XCTAssertEqual(opener.value as? String, "肩膀 · 杠铃")

        opener.tap()
        app.buttons["exercise-filter-clear"].tap()
        apply.tap()
        XCTAssertEqual(opener.value as? String, "全部动作")

        for movement in ["哑铃推举", "哑铃侧平举", "哑铃锤式弯举"] {
            app.applyExerciseFilter(movement, in: "record")
            XCTAssertEqual(opener.value as? String, movement)
        }
    }

    @MainActor private func check(english: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        let storage = "new-movements-" + (english ? "en-" : "zh-") + UUID().uuidString
        print("NEW_MOVEMENTS_STORAGE:" + storage)
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=" + storage,
                               "--reset-record-view-preferences", "-AppleLanguages", english ? "(en)" : "(zh-Hans)",
                               "-AppleLocale", english ? "en_US" : "zh_CN", "-records.appearance", english ? "dark" : "light"]
        if english { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launchOnRecords()
        let add = app.buttons["add-record"]
        XCTAssertTrue(add.waitForExistence(timeout: 15)); add.tap()
        let names = english ? ["Dumbbell Shoulder Press", "Barbell Row", "Dumbbell Curl"] : ["哑铃推举", "杠铃划船", "哑铃弯举"]
        for (index, name) in names.enumerated() {
            if index > 0 {
                app.buttons["add-record-set"].tap()
                // Adding a set focuses reps. Dismiss the number pad before
                // choosing a different exercise from the native menu.
                let done = app.buttons[english ? "Done" : "完成"].firstMatch
                if done.exists && done.isHittable { done.tap() }
            }
            let picker = app.buttons["record-set-exercise-\(index)"]
            reveal(picker, in: app); picker.tap()
            choose(name, in: app)
            XCTAssertEqual(picker.value as? String, name)
            let weight = app.textFields["record-set-\(index + 1)-weight-field"]
            reveal(weight, in: app); fill(weight, with: ["20", "30", "8"][index])
            let reps = app.textFields["record-set-\(index + 1)-reps-field"]
            reveal(reps, in: app); fill(reps, with: ["8", "10", "12"][index])
        }
        let done = app.buttons[english ? "Done" : "完成"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        let save = app.buttons["save-record"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        capture(app, english ? "new-movements-editor-en-large" : "new-movements-editor-zh")
        save.tap()
        let row = app.buttons["history-record"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        XCTAssertTrue(row.label.contains(names[1]))
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["record-total-reps"].firstMatch.waitForExistence(timeout: 5))
        capture(app, english ? "new-movements-detail-en-large" : "new-movements-detail-zh")
        XCTAssertFalse(app.staticTexts["exercise-tags-bicep_curl"].exists)
        var remaining = Set(names)
        for _ in 0..<7 {
            remaining = remaining.filter { name in
                !app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", name)).firstMatch.exists
            }
            if remaining.isEmpty { break }
            app.swipeUp()
        }
        XCTAssertTrue(remaining.isEmpty, "Missing exercise sections: \(remaining)")
        app.terminate(); app.launchOnRecords()
        XCTAssertTrue(app.buttons["history-record"].firstMatch.waitForExistence(timeout: 12))
        let filter = app.buttons["record-exercise-filter"]
        for name in names {
            app.applyExerciseFilter(name, in: "record")
            let activeFilter = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", name), object: filter)
            XCTAssertEqual(XCTWaiter.wait(for: [activeFilter], timeout: 5), .completed)
            XCTAssertTrue(app.buttons["history-record"].firstMatch.waitForExistence(timeout: 5))
        }
        capture(app, english ? "new-movements-record-filter-en" : "new-movements-record-filter-zh")
        app.recordTab(3).tap()
        let metric = app.buttons["trend-metric"]
        XCTAssertTrue(metric.waitForExistence(timeout: 5)); metric.tap()
        app.buttons["trend-metric-reps"].tap()
        checkExerciseHighlight(in: app, english: english)
        for (name, reps) in zip(names, ["8", "10", "12"]) {
            app.applyExerciseFilter(name, in: "trend")
            let value = app.descendants(matching: .any)["trend-summary-value"].firstMatch
            reveal(value, in: app, scrollID: "trends-scroll")
            let correct = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", reps), object: value)
            XCTAssertEqual(XCTWaiter.wait(for: [correct], timeout: 8), .completed)
        }
        let chart = app.descendants(matching: .any)["trend-chart"].firstMatch
        reveal(chart, in: app, scrollID: "trends-scroll")
        XCTAssertGreaterThan(chart.frame.height, 100)
        capture(app, english ? "new-movements-trends-en" : "new-movements-trends-zh")
        if !english { checkTags(in: app) }
        app.terminate()
    }

    @MainActor private func checkExerciseHighlight(in app: XCUIApplication, english: Bool) {
        let curl = app.buttons["insights-exercise-bicep_curl"]
        let row = app.buttons["insights-exercise-barbell_row"]
        let press = app.buttons["insights-exercise-dumbbell_shoulder_press"]
        let total = app.descendants(matching: .any)["trend-summary-value"].firstMatch
        let clear = app.buttons["exercise-distribution-clear"]
        reveal(curl, in: app, scrollID: "trends-scroll")
        curl.tap()
        XCTAssertTrue(curl.isSelected)
        XCTAssertTrue(row.exists && press.exists)
        XCTAssertTrue((total.value as? String ?? "").contains("30"))
        capture(app, english ? "trend-highlight-curl-en-large" : "trend-highlight-curl-zh")
        reveal(row, in: app, scrollID: "trends-scroll")
        row.tap()
        XCTAssertTrue(row.isSelected)
        XCTAssertFalse(curl.isSelected)
        row.tap()
        XCTAssertFalse(row.isSelected)
        XCTAssertFalse(clear.exists)

        reveal(curl, in: app, scrollID: "trends-scroll")
        curl.tap()
        reveal(clear, in: app, scrollID: "trends-scroll")
        let center = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: clear.frame.midX - app.frame.minX, dy: clear.frame.midY - app.frame.minY))
        clear.tap()
        XCTAssertFalse(curl.isSelected)
        // The 12-rep curl occupies the first 40% of the ring, including its rightmost point.
        center.withOffset(CGVector(dx: 38, dy: 0)).tap()
        XCTAssertTrue(curl.isSelected)
        center.withOffset(CGVector(dx: -38, dy: -38)).tap()
        XCTAssertFalse(curl.isSelected)
        XCTAssertTrue(row.exists && press.exists)
    }

    @MainActor private func checkTags(in app: XCUIApplication) {
        let value = app.descendants(matching: .any)["trend-summary-value"].firstMatch
        func openFilter() {
            app.buttons["trend-metric"].tap()
            app.buttons["trend-exercise-filter"].tap()
        }
        func confirmReps(_ reps: String) {
            let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", reps + " 次"), object: value)
            XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 8), .completed)
        }

        openFilter()
        app.buttons["exercise-filter-tags"].tap()
        choose("哑铃", in: app)
        choose("肩膀", in: app)
        app.buttons["exercise-filter-apply"].tap()
        confirmReps("8")

        openFilter()
        app.buttons["exercise-filter-tags"].tap()
        choose("手臂", in: app)
        app.buttons["exercise-filter-apply"].tap()
        confirmReps("20")

        openFilter()
        app.buttons["exercise-filter-clear"].tap()
        app.buttons["取消"].tap()
        confirmReps("20")
    }

    @MainActor private func fill(_ field: XCUIElement, with text: String) {
        field.tap()
        let old = field.value as? String ?? ""
        if !old.isEmpty && old != "—" {
            field.typeKey("a", modifierFlags: .command)
        }
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }
    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication, scrollID: String = "record-editor-scroll") {
        let scroll = app.descendants(matching: .any)[scrollID].firstMatch
        for _ in 0..<10 {
            // The system can report a partially visible input as hittable while
            // its center is under the pinned command bar.
            let viewport = scroll.frame.intersection(app.frame)
            let bottom = scrollID == "record-editor-scroll"
                ? min(viewport.maxY, app.buttons["save-record"].frame.minY) : viewport.maxY
            if element.exists && element.isHittable &&
                element.frame.midY >= viewport.minY + 8 && element.frame.midY < bottom - 12 { return }
            let above = element.exists && element.frame.midY < viewport.minY + 8
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.35 : 0.60))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.60 : 0.35))
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable)
    }
    @MainActor private func choose(_ name: String, in app: XCUIApplication) {
        // Native menus lazily create lower rows at large accessibility sizes.
        for _ in 0..<6 {
            let matches = app.buttons.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex
            if let option = matches.last(where: { $0.isHittable }) { option.tap(); return }
            app.swipeUp()
        }
        capture(app, "unavailable-native-menu"); XCTFail("Visible option missing: " + name)
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        print("NEW_MOVEMENTS_SCREEN:" + name)
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-AX"; tree.lifetime = .keepAlways; add(tree)
    }
}
