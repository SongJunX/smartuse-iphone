import XCTest
import WebKit
@testable import Smartuse

/// Exercise a real, isolated WKWebView. No network, mock DOM or user permissions.
@MainActor
final class BrowserTests: XCTestCase {
    private func waitFor(_ condition: () -> Bool) async throws {
        let limit = ContinuousClock.now.advanced(by: .seconds(45))
        while !condition() {
            guard .now < limit else { throw Issue.stale }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func page() async throws -> Browser {
        let driver = Browser(url: nil, initial: "")
        driver.web.frame = CGRect(x: 0, y: 0, width: 393, height: 720)
        try await waitFor { !driver.loading }
        return driver
    }

    func testIsolatedCommandsWithExplicitApproval() async throws {
        let driver = try await page()
        let isolated = try await driver.web.evaluateJavaScript("typeof smartuse") as? String
        XCTAssertEqual(isolated, "undefined")
        driver.run(L10n.t("제주 입력해 줘", "Type Jeju"), mode: .local)
        try await waitFor { !driver.busy }
        let write = try XCTUnwrap(driver.approval, driver.status)
        let before = try await driver.web.evaluateJavaScript("document.querySelector('input').value") as? String
        XCTAssertEqual(before, "")
        driver.confirm(write)
        try await waitFor { !driver.busy }
        let after = try await driver.web.evaluateJavaScript("document.querySelector('input').value") as? String
        XCTAssertEqual(after, L10n.t("제주", "Jeju"))
        driver.run(L10n.t("제주 눌러줘", "Tap Jeju"), mode: .local)
        try await waitFor { !driver.busy }
        let tap = try XCTUnwrap(driver.approval, driver.status)
        driver.confirm(tap)
        try await waitFor { !driver.busy }
        let heading = try await driver.web.evaluateJavaScript("document.querySelector('h1').innerText") as? String
        XCTAssertEqual(heading, L10n.t("제주 산책 코스", "Jeju walking route"))
        driver.confirm(tap)
        XCTAssertFalse(driver.busy, "Consumed confirmation cannot be replayed")
    }

    func testRefusesReplacedTargetAfterApproval() async throws {
        let driver = try await page()
        driver.run(L10n.t("강릉 눌러줘", "Tap Gangneung"), mode: .local)
        try await waitFor { !driver.busy }
        let tap = try XCTUnwrap(driver.approval, driver.status)
        _ = try await driver.web.evaluateJavaScript("const old = document.querySelector('button'); old.replaceWith(old.cloneNode(true)); true")
        driver.confirm(tap)
        try await waitFor { !driver.busy }
        XCTAssertEqual(driver.status, Issue.stale.localizedDescription)
    }

    func testSensitiveFieldsAndCancellation() async throws {
        let driver = try await page()
        _ = try await driver.web.evaluateJavaScript("document.querySelector('input').type='password'; true")
        driver.run(L10n.t("강릉 입력해 줘", "Type Gangneung"), mode: .local)
        try await waitFor { !driver.busy }
        XCTAssertNil(driver.approval)
        XCTAssertEqual(driver.status, Issue.none(L10n.t("입력란", "text field")).localizedDescription)
        driver.run(L10n.t("강릉 눌러줘", "Tap Gangneung"), mode: .local)
        driver.abort("stop")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertNil(driver.approval)
        XCTAssertEqual(driver.status, "stop")
    }

    func testPointerTourCompletesAndStaysOffline() async throws {
        let driver = Browser(url: nil, initial: "", sandboxDemo: true)
        driver.web.frame = CGRect(x: 0, y: 0, width: 375, height: 420)
        try await waitFor { !driver.loading }
        XCTAssertFalse(driver.busy)
        XCTAssertFalse(driver.completed)
        driver.showDemo()
        try await waitFor { !driver.loading && !driver.busy }
        XCTAssertTrue(driver.completed, driver.status)
        XCTAssertNil(driver.approval)
        driver.open(try XCTUnwrap(URL(string: "https://example.org")))
        XCTAssertTrue(driver.address.isEmpty)
        XCTAssertFalse(driver.loading)
    }

    func testPointerClickRechecksTheVisibleControl() async throws {
        let driver = try await page()
        driver.run(L10n.t("강릉 찾아줘", "Find Gangneung"), mode: .local)
        try await waitFor { !driver.busy }
        driver.clickPointer()
        try await waitFor { !driver.busy }
        let approval = try XCTUnwrap(driver.approval, driver.status)
        XCTAssertEqual(approval.element?.label, L10n.t("강릉", "Gangneung"))
        driver.confirm(approval)
        try await waitFor { !driver.busy }
        let title = try await driver.web.evaluateJavaScript("document.querySelector('h1').innerText") as? String
        XCTAssertEqual(title, L10n.t("강릉 산책 코스", "Gangneung walking route"))
    }

    func testPointerBounds() {
        var p = PointerPosition()
        p.move(CGSize(width: 30, height: -40), over: .zero)
        XCTAssertEqual(p, PointerPosition())
        p.move(CGSize(width: 400, height: -200), over: CGSize(width: 100, height: 100))
        XCTAssertLessThan(p.x, 1)
        XCTAssertGreaterThan(p.x, 0.99)
        XCTAssertGreaterThan(p.y, 0)
        XCTAssertLessThan(p.y, 0.01)
    }
}
