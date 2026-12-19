import XCTest
import CoreGraphics
@testable import Smartuse

final class GuidePolicyTests: XCTestCase {
    private func line(_ label: String, _ confidence: Float = 0.94) -> GuidePolicy.Line {
        .init(text: label, confidence: confidence, box: CGRect(x: 0.25, y: 0.5, width: 0.25, height: 0.125))
    }

    func testOnlyWholeLabelsMatchAfterCaseAndWhitespaceNormalization() {
        let target = GuidePolicy.Decision.target(CGPoint(x: 0.375, y: 0.5625))
        XCTAssertEqual(GuidePolicy.locate("Battery  Health", in: [line("BATTERY Health")]), target)
        XCTAssertEqual(GuidePolicy.locate("배터리", in: [line("배터리".decomposedStringWithCanonicalMapping)]), target)
        XCTAssertEqual(GuidePolicy.locate("배터리", in: [line("배터리 성능 상태")]), .missing)
        XCTAssertEqual(GuidePolicy.locate("배터리", in: []), .missing)
    }

    func testRejectsDuplicateAndUncertainMatches() {
        XCTAssertEqual(GuidePolicy.locate("위치", in: [line("위치"), line("위치", 0.3)]), .ambiguous)
        XCTAssertEqual(GuidePolicy.locate("위치", in: [line("위치", 0.7)]), .ambiguous)
    }

    func testScreensWithSensitiveTextAndUnsafeQueriesAreBlocked() {
        for text in ["비밀 번호", "송금", "신용카드", "PayMent", "Buy", "delete", "Passcode", "주-문", "승 인", "로그인"] {
            XCTAssertFalse(GuidePolicy.accepts(text))
            XCTAssertEqual(GuidePolicy.locate("사진", in: [line("사진"), line(text)]), .restricted)
        }
        for query in ["", "a", "1234", "test\nclick", String(repeating: "a", count: 49)] {
            XCTAssertFalse(GuidePolicy.accepts(query))
        }
    }

    func testTargetsOutsideContentOrInSystemRegionsAreBlocked() {
        for box in [CGRect.zero, CGRect(x: 0, y: 0, width: 0.2, height: 0.03),
                    CGRect(x: -0.1, y: 0.5, width: 0.4, height: 0.1)] {
            let hit = GuidePolicy.Line(text: "사진", confidence: 1, box: box)
            XCTAssertEqual(GuidePolicy.locate("사진", in: [hit]), .restricted)
        }
    }

    func testDisplacementAcceptsOnlyFinitePortraitMeasurements() throws {
        let target = CGPoint(x: 0.5, y: 0.5)
        let size = CGSize(width: 390, height: 844)
        let move = try XCTUnwrap(GuidePolicy.displacement(to: target, size: size, gain: 1))
        XCTAssertEqual(move.x, 148)
        XCTAssertEqual(move.y, 422)
        XCTAssertNil(GuidePolicy.displacement(to: target, size: size, gain: 0))
        XCTAssertNil(GuidePolicy.displacement(to: CGPoint(x: CGFloat.nan, y: 0), size: size, gain: 1))
        XCTAssertNil(GuidePolicy.displacement(to: target, size: CGSize(width: 800, height: 390), gain: 1))
        XCTAssertEqual(GuidePolicy.description(of: target),
                       L10n.t("화면 가운데, 위에서 50퍼센트 지점에 있어요.", "Center, 50 percent from the top."))
    }

    func testBothScreenLanguagesAreCheckedRegardlessOfInterfaceLanguage() {
        let mixed = [line("Battery"), line("배터리")]
        let target = GuidePolicy.Decision.target(CGPoint(x: 0.375, y: 0.5625))
        XCTAssertEqual(GuidePolicy.locate("battery", in: mixed), target)
        XCTAssertEqual(GuidePolicy.locate("배터리", in: mixed), target)
        XCTAssertEqual(GuidePolicy.locate("Battery", in: mixed + [line("송금")]), .restricted)
        XCTAssertEqual(GuidePolicy.locate("배터리", in: mixed + [line("Bank Account")]), .restricted)
        XCTAssertEqual(GuidePolicy.description(of: CGPoint(x: 0.15, y: 0.75)),
                       L10n.t("화면 왼쪽 아래, 위에서 75퍼센트 지점에 있어요.", "Lower left, 75 percent from the top."))
    }

    func testOneReservationAndOneUsePerWindow() throws {
        let point = CGPoint(x: 0.25, y: 0.55)
        var window = GuidePolicy.ClickWindow(target: point)
        let id = try XCTUnwrap(window.reserve())
        XCTAssertNil(window.reserve())
        XCTAssertFalse(window.consume(ticket: UUID(), recheck: .target(point), fresh: true))
        XCTAssertTrue(window.consume(ticket: id, recheck: .target(point), fresh: true))
        XCTAssertFalse(window.consume(ticket: id, recheck: .target(point), fresh: true))
    }

    func testClickCannotBeReservedOrConfirmedAfterEightSeconds() throws {
        let now = ContinuousClock.now
        let point = CGPoint(x: 0.25, y: 0.55)
        var window = GuidePolicy.ClickWindow(target: point, opened: now)
        XCTAssertNil(window.reserve(at: now.advanced(by: .seconds(8))))
        let id = try XCTUnwrap(window.reserve(at: now.advanced(by: .seconds(7))))
        XCTAssertFalse(window.consume(ticket: id, recheck: .target(point), fresh: true,
                                      at: now.advanced(by: .seconds(8))))
    }

    func testFailedRecheckBurnsTheTicket() throws {
        let point = CGPoint(x: 0.25, y: 0.55)
        let moved = CGPoint(x: 0.25, y: 0.56)
        let checks: [GuidePolicy.Decision] = [.missing, .ambiguous, .restricted, .target(moved), .target(point)]
        for candidate in checks {
            var window = GuidePolicy.ClickWindow(target: point)
            let id = try XCTUnwrap(window.reserve())
            let fresh = candidate != .target(point)
            XCTAssertFalse(window.consume(ticket: id, recheck: candidate, fresh: fresh))
            XCTAssertFalse(window.consume(ticket: id, recheck: .target(point), fresh: true))
        }
    }
}
