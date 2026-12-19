import Foundation

struct Element: Codable, Identifiable, Equatable {
    let id: Int
    let label: String
    let editable: Bool
}

struct Proposal: Codable, Equatable {
    enum Action: String, Codable {
        case tap, find, type, scrollDown, scrollUp, back, done, ask
    }
    var action: Action
    var id: Int? = nil
    var text = ""
    var message = ""

    func checked(in items: [Element]) throws -> Element? {
        guard message.utf16.count <= 500, text.utf16.count <= 500,
              action == .type ? !text.clean.isEmpty : text.isEmpty else { throw Issue.invalid }
        switch action {
        case .tap, .type, .find:
            guard let id, let match = items.first(where: { $0.id == id }),
                  action != .type || match.editable else { throw Issue.stale }
            if action != .find && (Local.sensitive(match.label) || Local.privateText(text)) {
                throw Issue.sensitive
            }
            return match
        default:
            guard id == nil else { throw Issue.invalid }
            return nil
        }
    }
}

enum Issue: LocalizedError {
    case invalid, stale, sensitive, none(String), multiple, syntax, connection, cancelled
    var errorDescription: String? {
        switch self {
        case .invalid: return L10n.t("제안 형식이 올바르지 않아 중단했어요.", "The suggestion was invalid. Nothing ran.")
        case .stale: return L10n.t("화면이 바뀌었어요. 대상을 확인하고 다시 요청해 주세요.", "The page changed. Check the target and try again.")
        case .sensitive: return L10n.t("민감한 동작은 직접 진행해 주세요.", "Please complete this sensitive action yourself.")
        case .none(let name): return L10n.t("이 화면에서 ‘\(name)’ 항목을 찾지 못했어요.", "I couldn’t find “\(name)” on this page.")
        case .multiple: return L10n.t("비슷한 항목이 여러 개예요. 정확한 이름을 말하거나 직접 선택해 주세요.", "More than one item matches. Use the exact label or select it yourself.")
        case .syntax: return L10n.t("‘강릉 찾아줘’, ‘강릉 눌러줘’, ‘부산 입력해 줘’처럼 말해 보세요.", "Try “Find Gangneung”, “Tap Gangneung” or “Type Busan”.")
        case .connection: return L10n.t("AI 서버 주소와 세션 토큰, 연결 상태를 확인해 주세요.", "Check the AI server address, session token and network connection.")
        case .cancelled: return L10n.t("요청을 취소했어요.", "Request canceled.")
        }
    }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    fileprivate var unquoted: String {
        if count > 1, let first, let last, ["\"\"", "“”", "‘’", "''"].contains(String(first) + String(last)) {
            return String(dropFirst().dropLast()).clean
        }
        return self
    }

    fileprivate var spokenCommand: String {
        clean.capture(#"^(?:(?:could|would|can)\s+you\s+(?:please\s+)?|please\s+)(.+)$"#) ?? clean
    }
    var key: String { folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "ko_KR"))
        .filter { !$0.isWhitespace }.precomposedStringWithCanonicalMapping }
    func capture(_ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: self) else { return nil }
        let word = String(self[range]).clean
        return word.isEmpty ? nil : word
    }
}

enum Destination: Equatable {
    case web(URL?, String), screenshot(String), guide, launch(URL, String), help
}

enum Local {
    static func sensitive(_ input: String) -> Bool {
        let key = input.key.filter { $0.isLetter || $0.isNumber }
        return ["결제","구매","주문","송금","이체","탈퇴","삭제","게시","발송","전송","보내기","공유",
                "제출","비밀번호","로그인","인증","허용","동의","가입","예약확정","구독","pay","buy","submit",
                "delete","purchase","order","confirm","send","publish","share","transfer","password","login",
                "signin","subscribe","allow","agree","checkout","post","verify","otp","passcode"].contains { key.contains($0) }
    }

    static func privateText(_ s: String) -> Bool {
        if sensitive(s) || s.contains("@") { return true }
        return s.filter(\.isNumber).count >= 6 || s.contains("sk-")
    }

    static func https(_ raw: String) -> URL? {
        let trimmed = raw.clean
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace),
              !trimmed.contains("\\"), !trimmed.contains("@") else { return nil }
        let spec = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let parts = URLComponents(string: spec), parts.scheme?.lowercased() == "https",
              let host = parts.host, host.contains("."), !host.hasPrefix("."), parts.user == nil,
              parts.password == nil, !host.hasSuffix("."), !host.contains("..") else { return nil }
        return parts.url
    }

    static func route(_ command: String) -> Destination {
        let raw = command.spokenCommand
        if let url = https(raw) { return .web(url, "") }
        let s = raw.trimmingCharacters(in: CharacterSet(charactersIn: "!?。."))
        if ["도움말","예시","도와줘","help","helpme","examples","showexamples","showcommands","whatcanyoudo"].contains(s.key) { return .help }
        if ["포인터","마우스","실시간포인터","포인터켜줘","마우스켜줘","pointer","livepointer","mouse","openpointer","화면가이드","다른앱안내","guide","screenguide","openscreenguide","startscreenguide","liveguide"].contains(s.key) { return .guide }
        if ["웹열기","웹작업실","데모","연습","web","openweb","webworkspace","openwebworkspace","demo","practice","openbrowser"].contains(s.key) {
            return .web(nil, "")
        }
        if let address = s.capture(#"^(?:open|visit|go\s+to)\s+(?:(?:the\s+)?(?:website|site)\s+)?(\S+)$"#)
            ?? s.capture(#"^(\S+?)\s*(?:열어\s*줘|열기)$"#), let url = https(address) {
            return .web(url, "")
        }
        if ["스크린샷","사진","캡처","screenshot","screenshots","screenshotsearch","searchscreenshot",
            "searchascreenshot","openscreenshot","photo","findinscreenshot","findinascreenshot"].contains(s.key) {
            return .screenshot("")
        }
        if let name = s.capture(#"^(?:스크린샷|사진|캡처)(?:에서)?\s*(.*?)(?:을|를)?\s*(?:찾아\s*줘|찾기|표시해\s*줘)?$"#)
            ?? s.capture(#"^(?:find|locate|look\s+for|search\s+for)\s+(.+?)\s+(?:in|on)\s+(?:(?:a|the|my|this)\s+)?(?:screen\s*shot|photo|image)$"#)
            ?? s.capture(#"^(?:search\s+)?(?:(?:a|the|my|this)\s+)?(?:screen\s*shot|photo|image)\s+(?:for\s+)?(.+)$"#) {
            return .screenshot(name.unquoted)
        }
        if let place = s.capture(#"^지도에서\s*(.+?)(?:을|를)?\s*(?:찾아\s*줘|검색해\s*줘|검색|찾기|보여\s*줘)?$"#)
            ?? s.capture(#"^(?:find|show(?:\s+me)?|look\s+up|search(?:\s+for)?|open)\s+(.+?)\s+(?:in|on)\s+(?:apple\s+)?maps$"#)
            ?? s.capture(#"^(?:search\s+)?(?:apple\s+)?maps\s+(?:for\s+)?(.+)$"#) {
            let item = place.unquoted
            var u = URLComponents(string: "https://maps.apple.com/")!
            u.queryItems = [URLQueryItem(name: "q", value: item)]
            if let url = u.url { return .launch(url, L10n.t("지도에서 ‘\(item)’ 검색", "Search Maps for “\(item)”")) }
        }
        if let shortcut = s.capture(#"^단축어\s+(.+?)\s*(?:실행해\s*줘|실행)$"#)
            ?? s.capture(#"^run\s+(?:(?:the|my)\s+)?shortcut\s+(?:(?:called|named)\s+)?(.+)$"#)
            ?? s.capture(#"^run\s+(?:(?:the|my)\s+)?(.+?)\s+shortcut$"#) {
            let name = shortcut.unquoted
            guard !name.isEmpty else { return .help }
            var u = URLComponents(string: "shortcuts://run-shortcut")!
            u.queryItems = [URLQueryItem(name: "name", value: name)]
            if let url = u.url { return .launch(url, L10n.t("‘\(name)’ 단축어 실행", "Run the “\(name)” shortcut")) }
        }
        if let q = s.capture(#"^(?:웹에서\s*)?(.+?)(?:을|를)?\s*(?:검색해\s*줘|검색)$"#)
            ?? s.capture(#"^(?:search(?:\s+(?:(?:the\s+)?web|google))?(?:\s+for)?|web\s+search(?:\s+for)?|google)\s+(.+)$"#) {
            var u = URLComponents(string: "https://www.google.com/search")!
            u.queryItems = [URLQueryItem(name: "q", value: q)]
            if let url = u.url { return .web(url, "") }
        }
        if let url = https(s) { return .web(url, "") }
        return .web(nil, raw)
    }

    static func propose(_ command: String, on items: [Element]) throws -> Proposal {
        let raw = command.spokenCommand
        let s = raw.trimmingCharacters(in: CharacterSet(charactersIn: "!?。."))
        switch s.key {
        case "아래로", "아래로스크롤", "내려줘", "내려", "스크롤", "scrolldown": return Proposal(action: .scrollDown)
        case "위로", "위로스크롤", "올려줘", "올려", "scrollup": return Proposal(action: .scrollUp)
        case "이전", "뒤로", "뒤로가기", "back", "goback", "previouspage": return Proposal(action: .back)
        case "멈춰", "그만", "중지", "취소", "stop", "cancel": throw Issue.cancelled
        default: break
        }
        if let text = s.capture(#"^(?:검색창에\s*)?(.+?)\s*입력(?:해\s*줘|해|하기)?[.!]?$"#)
            ?? raw.capture(#"^(?:type|enter|input)\s+(.+)$"#) {
            let fields = items.filter(\.editable)
            guard !fields.isEmpty else { throw Issue.none(L10n.t("입력란", "text field")) }
            guard fields.count == 1 else { throw Issue.multiple }
            return Proposal(action: .type, id: fields[0].id, text: text)
        }
        let tap = s.capture(#"^(.+?)(?:을|를)?\s*(?:눌러(?:\s*줘)?|누르기|열어(?:\s*줘)?|클릭(?:해\s*줘)?|선택(?:해\s*줘)?)[.!]?$"#)
            ?? s.capture(#"^(?:tap|click|select|press|open)(?:\s+on)?\s+(.+)$"#)
        let find = s.capture(#"^(.+?)(?:을|를)?\s*(?:찾아(?:\s*줘)?|찾기|어디야|표시해\s*줘)[.!?]?$"#)
            ?? s.capture(#"^(?:find|locate|highlight|show\s+me|where\s+is)\s+(.+)$"#)
        guard let target = (tap ?? find)?.unquoted, !target.isEmpty else { throw Issue.syntax }
        let exact = items.filter { $0.label.key == target.key }
        let matches = exact.isEmpty && tap == nil ? items.filter { $0.label.key.contains(target.key) } : exact
        guard !matches.isEmpty else { throw Issue.none(target) }
        guard matches.count == 1 else { throw Issue.multiple }
        return Proposal(action: tap == nil ? .find : .tap, id: matches[0].id)
    }
}
