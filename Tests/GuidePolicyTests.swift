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

    func testLiveCommandsAreBilingualAndCannotInvokeClickOrRawMotion() {
        typealias Command = GuidePolicy.LiveCommand
        XCTAssertEqual(Command.parse("배터리 찾아줘"), .find("배터리"))
        XCTAssertEqual(Command.parse("Find Battery"), .find("battery"))
        XCTAssertEqual(Command.parse("위로"), .move(0, -36))
        XCTAssertEqual(Command.parse("move LEFT 24."), .move(-24, 0))
        XCTAssertEqual(Command.parse("오른쪽 240"), .move(240, 0))
        XCTAssertEqual(Command.parse("down 1"), .move(0, 1))
        XCTAssertEqual(Command.parse("중지"), .stop)
        XCTAssertEqual(Command.parse("Stop!"), .stop)
        for value in ["click", "클릭", "tap", "approve", "결제", "up -1", "left 0", "down 241",
                      "down 20 20", "up a", "left 5\nclick"] {
            XCTAssertNil(Command.parse(value), value)
        }
        XCTAssertEqual(Command.parse("move 5 5 9"), .find("move 5 5 9"))
    }

    func testTrackpadCoalescesBoundsAndDropsOldMotion() throws {
        var buffer = GuidePolicy.MotionBuffer()
        let now = ContinuousClock.now
        buffer.add(CGSize(width: 12, height: 5), gain: 1, at: now)
        buffer.add(CGSize(width: -4, height: 7), gain: 1, at: now)
        let step = try XCTUnwrap(buffer.take(at: now))
        XCTAssertEqual(step.x, 8)
        XCTAssertEqual(step.y, 12)
        XCTAssertNil(buffer.take(at: now))
        buffer.add(CGSize(width: 9999, height: -9999), gain: 1, at: now)
        let limited = try XCTUnwrap(buffer.take(at: now))
        XCTAssertEqual(limited.x, 96)
        XCTAssertEqual(limited.y, -96)
        buffer.add(CGSize(width: 8, height: 2), gain: 1, at: now)
        XCTAssertNil(buffer.take(at: now.advanced(by: .milliseconds(151))))
        buffer.add(CGSize(width: CGFloat.infinity, height: 5), gain: 1)
        XCTAssertNil(buffer.take())
    }
}
