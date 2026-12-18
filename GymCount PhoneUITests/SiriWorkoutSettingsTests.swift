import XCTest

@MainActor
final class SiriWorkoutSettingsTests: XCTestCase {
    private func openSettings(english: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-test", "--ui-test-storage-id=siri-voice-settings",
                               "-AppleLanguages", english ? "(en)" : "(zh-Hans)",
                               "-AppleLocale", english ? "en_US" : "zh_CN",
                               "-records.appearance", english ? "dark" : "light"]
        if english { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let settings = app.recordTab(2)
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        let entry = app.buttons["settings-siri"]
        reveal(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.navigationBars[english ? "Start with Siri" : "Siri 语音启动"].waitForExistence(timeout: 5))
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<14 {
            if element.exists && element.isHittable { return }
            app.swipeUp(velocity: .slow)
        }
        XCTFail("Control not reachable: \(element)\n\(app.debugDescription)")
    }

    private func screenshot(_ name: String, app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testChinesePhrases() {
        let app = openSettings()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'siri-shortcut-'"))
        XCTAssertEqual(rows.count, 10)
        XCTAssertFalse(app.buttons["siri-shortcut-deadlift"].exists)
        XCTAssertFalse(app.buttons["siri-shortcut-barbell_row"].exists)
        let curl = app.buttons["siri-shortcut-bicep_curl"]
        reveal(curl, in: app)
        XCTAssertEqual(curl.label, "开始哑铃弯举")
        screenshot("siri-zh", app: app)
    }

    #if targetEnvironment(simulator)
    func testPersonalShortcutEditor() throws {
        // The system may create a shortcut as soon as the sheet opens.
        try XCTSkipUnless(Bundle(for: Self.self).bundleIdentifier == "com.flyingrtx.GymCount.SiriVoiceQA.PhoneUITests")
        let app = openSettings()
        let curl = app.buttons["siri-shortcut-bicep_curl"]
        reveal(curl, in: app)
        curl.tap()
        let done = app.buttons.matching(NSPredicate(format: "label IN %@", ["完成", "Done"])).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 8), app.debugDescription)
        let phrase = app.textViews.matching(NSPredicate(format: "value CONTAINS %@", "开始哑铃弯举")).firstMatch
        XCTAssertTrue(phrase.exists, app.debugDescription)
        screenshot("siri-editor", app: app)
        done.tap()
        let edited = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '编辑'"), object: curl)
        wait(for: [edited], timeout: 5)
        curl.tap()
        let remove = app.buttons.matching(NSPredicate(format: "label IN %@", ["移除快捷指令", "Remove Shortcut"])).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 8), app.debugDescription)
        remove.tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 1) {
            app.alerts.firstMatch.buttons["移除快捷指令"].tap()
        }
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '添加'"), object: curl)
        wait(for: [cleared], timeout: 5)
    }
    #endif

    func testLargeTextAndShortcutsLink() {
        let app = openSettings(english: true)
        let curl = app.buttons["siri-shortcut-hammer_curl"]
        reveal(curl, in: app)
        XCTAssertEqual(curl.label, "Start Dumbbell Hammer Curl")
        screenshot("siri-en-large", app: app)
        let manual = app.buttons["Set up in Shortcuts"]
        reveal(manual, in: app)
        manual.tap()
        reveal(app.buttons["siri-open-shortcuts"], in: app)
        screenshot("siri-manual-en-large", app: app)
    }
}
