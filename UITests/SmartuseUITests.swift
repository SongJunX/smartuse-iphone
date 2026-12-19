import XCTest

final class SmartuseUITests: XCTestCase {
    @MainActor func testKoreanTour() { tour(english: false) }
    @MainActor func testEnglishTour() { tour(english: true) }
    @MainActor func testKoreanScan() { scan(english: false) }
    @MainActor func testEnglishScan() { scan(english: true) }

    @MainActor
    private func launch(english: Bool) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-smartuseLanguage", english ? "en" : "ko"]
        app.launch()
        XCTAssertTrue(app.buttons["home.web"].waitForExistence(timeout: 35))
        XCTAssertEqual(app.buttons["home.settings"].label, english ? "Settings" : "설정")
        return app
    }

    @MainActor
    private func tour(english: Bool) {
        let app = launch(english: english)
        let suffix = english ? "-en" : "-ko"
        func status(_ part: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "identifier == 'status' AND label CONTAINS %@", part)).firstMatch
        }
        snapshot("Home" + suffix)
        app.buttons["home.web"].tap()
        let find = app.buttons[english ? "Find Gangneung" : "강릉 찾아줘"]
        XCTAssertTrue(find.waitForExistence(timeout: 30))
        XCTAssertTrue(status(english ? "Try “Find" : "말해 보세요").waitForExistence(timeout: 60))
        XCTAssertTrue(find.isEnabled)
        find.tap()
        XCTAssertTrue(status(english ? "Highlighted" : "위치를 표시").waitForExistence(timeout: 25))
        snapshot("Find" + suffix)
        app.buttons[english ? "Tap Gangneung" : "강릉 눌러줘"].tap()
        let approve = app.buttons["approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 25))
        snapshot("Confirm" + suffix)
        approve.tap()
        let requested = status(english ? "Action requested" : "동작 요청")
        XCTAssertTrue(requested.waitForExistence(timeout: 25))
        snapshot("Trip" + suffix)
        app.buttons[english ? "Tap List" : "목록 눌러줘"].tap()
        XCTAssertTrue(approve.waitForExistence(timeout: 25))
        approve.tap()
        XCTAssertTrue(requested.waitForExistence(timeout: 25))
    }

    @MainActor
    private func scan(english: Bool) {
        let app = launch(english: english)
        app.buttons["home.scan"].tap()
        let demo = app.buttons["screenshot.demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 25))
        demo.tap()
        let query = app.textFields["screenshot.query"]
        XCTAssertTrue(query.waitForExistence(timeout: 45))
        XCTAssertTrue(app.buttons[english ? "Zoom in" : "확대"].waitForExistence(timeout: 35))
        XCTAssertEqual(query.value as? String, english ? "Battery" : "배터리")
        snapshot(english ? "Scan-en" : "Scan-ko")
    }

    @MainActor
    func testChangingLanguageInSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 35))
        let wasEnglish = settings.label == "Settings"
        for english in [!wasEnglish, wasEnglish] {
            settings.tap()
            let option = app.buttons[english ? "English" : "한국어"]
            XCTAssertTrue(option.waitForExistence(timeout: 15))
            if english { snapshot("Language-ko") } else { snapshot("Language-en") }
            option.tap()
            let changed = NSPredicate(format: "identifier == 'home.settings' AND label == %@", english ? "Settings" : "설정")
            XCTAssertTrue(app.buttons.matching(changed).firstMatch.waitForExistence(timeout: 15))
            app.terminate()
            app.launch()
            XCTAssertTrue(app.buttons.matching(changed).firstMatch.waitForExistence(timeout: 25))
        }
    }

    @MainActor func testEnglishPointerDemo() { pointerDemo(english: true) }
    @MainActor func testKoreanPointerDemo() { pointerDemo(english: false) }

    @MainActor
    private func pointerDemo(english: Bool) {
        let app = launch(english: english)
        XCTAssertTrue(app.buttons["home.assistive"].exists)
        XCTAssertTrue(app.buttons["home.esp32"].exists)
        if english {
            let pad = app.buttons["pointer.pad"]
            XCTAssertTrue(pad.waitForExistence(timeout: 12))
            let middle = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: -70, dy: 0)))
            pad.tap()
        } else {
            app.buttons["home.demo"].tap()
        }
        let done = app.staticTexts.matching(NSPredicate(format: "identifier == 'demo.status' AND label CONTAINS %@",
                                                          english ? "Opened the Jeju" : "제주 산책 코스를 열었어요")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 60))
        snapshot(english ? "Demo-en" : "Demo-ko")
        app.buttons["demo.replay"].tap()
        let stop = app.buttons["demo.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        stop.tap()
        XCTAssertTrue(app.buttons["demo.replay"].waitForExistence(timeout: 15))
        XCTAssertFalse(done.exists)
    }

    @MainActor private func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
