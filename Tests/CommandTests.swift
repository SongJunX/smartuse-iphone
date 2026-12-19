import XCTest
@testable import Smartuse

final class CommandTests: XCTestCase {
    private let city = Element(id: 17, label: "강릉", editable: false)
    private let field = Element(id: 19, label: "검색", editable: true)

    func testRoutesKoreanCommands() {
        XCTAssertEqual(Local.route("스크린샷에서 배터리 찾아줘"), .screenshot("배터리"))
        XCTAssertEqual(Local.route("사진"), .screenshot(""))
        XCTAssertEqual(Local.route("강릉 눌러줘"), .web(nil, "강릉 눌러줘"))
        XCTAssertEqual(Local.route("화면 가이드"), .guide)
        XCTAssertEqual(Local.route("도움말"), .help)
        XCTAssertEqual(Local.route("example.org 열어 줘"), .web(URL(string: "https://example.org"), ""))
    }

    func testEnglishCommandsInEitherInterfaceLanguage() {
        XCTAssertEqual(Local.route("Find Battery in a screenshot"), .screenshot("Battery"))
        XCTAssertEqual(Local.route("Search my screenshot for Wi-Fi"), .screenshot("Wi-Fi"))
        XCTAssertEqual(Local.route("Screenshot"), .screenshot(""))
        XCTAssertEqual(Local.route("Could you find 배터리 in this photo?"), .screenshot("배터리"))
        XCTAssertEqual(Local.route("Screen guide"), .guide)
        XCTAssertEqual(Local.route("Open web workspace"), .web(nil, ""))
        XCTAssertEqual(Local.route("Help!"), .help)
        XCTAssertEqual(Local.route("Please open example.org."), .web(URL(string: "https://example.org"), ""))
        XCTAssertEqual(Local.route("Go to https://example.org/trip?q=Jeju"), .web(URL(string: "https://example.org/trip?q=Jeju"), ""))
        XCTAssertEqual(Local.route("Open http://example.org"), .web(nil, "Open http://example.org"))
        XCTAssertEqual(Local.route("Tap Gangneung"), .web(nil, "Tap Gangneung"))
    }

    func testEnglishMapShortcutAndWebQueriesStayInOneParameter() {
        for command in ["Find Seoul & Busan in Maps", "Search Apple Maps for Seoul & Busan"] {
            guard case let .launch(url, _) = Local.route(command) else { return XCTFail(command) }
            XCTAssertEqual(url.host, "maps.apple.com")
            XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                           [.init(name: "q", value: "Seoul & Busan")])
        }
        for command in ["Run shortcut Morning & News", "Run my “Morning & News” shortcut"] {
            guard case let .launch(url, _) = Local.route(command) else { return XCTFail(command) }
            XCTAssertEqual(url.scheme, "shortcuts")
            XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                           [.init(name: "name", value: "Morning & News")])
        }
        for command in ["Search the web for 한강 & Seoul", "Search Google for 한강 & Seoul", "웹에서 한강 & Seoul 검색해 줘"] {
            guard case let .web(url?, _) = Local.route(command) else { return XCTFail(command) }
            XCTAssertEqual(url.host, "www.google.com")
            XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                           [.init(name: "q", value: "한강 & Seoul")])
        }
    }

    func testEnglishAndMixedLanguageWebSteps() throws {
        let english = Element(id: 5, label: "Gangneung", editable: false)
        XCTAssertEqual(try Local.propose("Tap Gangneung.", on: [english]), Proposal(action: .tap, id: 5))
        XCTAssertEqual(try Local.propose("Where is Gang?", on: [english]), Proposal(action: .find, id: 5))
        XCTAssertEqual(try Local.propose("Please tap 강릉", on: [city]), Proposal(action: .tap, id: 17))
        XCTAssertEqual(try Local.propose("Gangneung 눌러 줘", on: [english]), Proposal(action: .tap, id: 5))
        XCTAssertEqual(try Local.propose("Type Jeju!", on: [field]), Proposal(action: .type, id: 19, text: "Jeju!"))
        XCTAssertEqual(try Local.propose("Scroll up", on: []), Proposal(action: .scrollUp))
        XCTAssertEqual(try Local.propose("Scroll down.", on: []), Proposal(action: .scrollDown))
        XCTAssertEqual(try Local.propose("Go back", on: []), Proposal(action: .back))
        XCTAssertThrowsError(try Local.propose("Cancel", on: []))
        XCTAssertThrowsError(try Local.propose("Tap Gang", on: [english]))
        XCTAssertThrowsError(try Local.propose("Click Gangneung", on: [english, english]))
    }

    func testRoutesPercentEncodedParameters() throws {
        guard case let .launch(url, _) = Local.route("지도에서 A&B 찾아줘") else { return XCTFail() }
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems, [.init(name: "q", value: "A&B")])
        guard case let .launch(shortcut, _) = Local.route("단축어 환율 & 뉴스 실행") else { return XCTFail() }
        XCTAssertEqual(URLComponents(url: shortcut, resolvingAgainstBaseURL: false)?.queryItems,
                       [.init(name: "name", value: "환율 & 뉴스")])
    }

    func testURLValidation() {
        XCTAssertEqual(Local.https("example.org")?.scheme, "https")
        for s in ["data:text/plain,Hi", "http://example.org", "javascript:alert(1)", "https://abc@t.example", "a b.c", "ftp://a.b"] {
            XCTAssertNil(Local.https(s), s)
        }
    }

    func testExactTargetsAndPartialFind() throws {
        XCTAssertEqual(try Local.propose("강릉을 눌러 줘", on: [city]), Proposal(action: .tap, id: 17))
        XCTAssertEqual(try Local.propose("강 찾아줘", on: [city]), Proposal(action: .find, id: 17))
        XCTAssertThrowsError(try Local.propose("강 눌러줘", on: [city]))
        XCTAssertThrowsError(try Local.propose("강릉 눌러줘", on: [city,city]))
        XCTAssertThrowsError(try Local.propose("멈춰", on: [city]))
    }

    func testTypingOnlyInUniqueField() throws {
        XCTAssertEqual(try Local.propose("제주 입력해 줘", on: [city,field]),
                       Proposal(action: .type, id: 19, text: "제주"))
        XCTAssertThrowsError(try Local.propose("제주 입력해줘", on: [field,field]))
        XCTAssertThrowsError(try Proposal(action: .type, id: 17, text: "text").checked(in: [city]))
    }

    func testStaleAndMalformedProposals() throws {
        XCTAssertThrowsError(try Proposal(action: .tap, id: 6).checked(in: [city]))
        XCTAssertThrowsError(try Proposal(action: .scrollUp, id: 17).checked(in: [city]))
        XCTAssertThrowsError(try Proposal(action: .tap, id: 17, text: "extra").checked(in: [city]))
        XCTAssertEqual(try Proposal(action: .tap, id: 17).checked(in: [city]), city)
    }

    func testSensitiveActions() {
        for name in ["지금 결 제", "전송", "Delete", "로 그 인", "BUY", "보내기"] {
            XCTAssertThrowsError(try Proposal(action: .tap, id: 0)
                .checked(in: [.init(id: 0, label: name, editable: false)]))
        }
    }

    @MainActor func testOnlySecureOrLoopbackEndpoint() {
        let p = Planner()
        p.token = String(repeating: "x", count: 32)
        p.address = "http://lan.example"
        XCTAssertFalse(p.ready)
        p.address = "https://user@lan.example"
        XCTAssertFalse(p.ready)
        p.address = "http://127.0.0.1:8787"
        XCTAssertEqual(p.endpoint?.absoluteString, "http://127.0.0.1:8787/v1/plan")
        XCTAssertTrue(p.ready)
    }
}
