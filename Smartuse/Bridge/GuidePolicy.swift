import CoreGraphics
import Foundation

/// OCR is untrusted, including labels and their geometry. No OCR text becomes a board command.
enum GuidePolicy {
    struct Line {
        let text: String
        let confidence: Float
        let box: CGRect // Normalized, origin at the top left.
    }

    enum Decision: Equatable {
        case missing, ambiguous, restricted, target(CGPoint)
    }

    private static func normalize(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased()
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // A screen may contain either language, independent of the interface language.
    private static func restricted(_ text: String) -> Bool {
        let compact = normalize(text).filter { $0.isLetter || $0.isNumber }
        return [
            "암호", "비밀번호", "결제", "송금", "이체", "계좌", "신용카드", "인증", "삭제",
            "초기화", "구매", "주문", "보내기", "전송", "승인", "허용", "패스키", "로그인", "잠금",
            "제출", "가입", "발송", "게시", "탈퇴", "구독", "동의", "보안코드", "인출", "체크카드",
            "password", "passcode", "passkey", "verification", "securitycode", "unlock",
            "pay", "buy", "checkout", "purchase", "creditcard", "transfer", "delete", "erase",
            "order", "confirm", "subscribe", "verify", "otp", "agree", "publish",
            "bankaccount", "debitcard", "withdraw", "authorize", "factoryreset", "lockscreen", "signup",
            "submit", "send", "allow", "approve", "signin", "login", "faceid", "touchid"
        ].contains { compact.contains($0) }
    }

    static func accepts(_ query: String) -> Bool {
        let key = normalize(query)
        return (2...48).contains(key.count)
            && key.contains(where: \.isLetter)
            && query.rangeOfCharacter(from: .controlCharacters) == nil
            && !restricted(key)
    }

    static func locate(_ query: String, in lines: [Line]) -> Decision {
        guard accepts(query), !lines.contains(where: { restricted($0.text) }) else { return .restricted }
        let key = normalize(query)
        let matches = lines.filter { normalize($0.text) == key }
        guard let line = matches.first else { return .missing }
        guard matches.count == 1, line.confidence >= 0.75 else { return .ambiguous }
        let box = line.box
        guard !box.isEmpty, CGRect(x: 0, y: 0, width: 1, height: 1).contains(box),
              (0.025...0.975).contains(box.midX), (0.07...0.94).contains(box.midY) else {
            return .restricted
        }
        return .target(CGPoint(x: box.midX, y: box.midY))
    }

    static func description(of point: CGPoint) -> String {
        let row = point.y < 0.33 ? 0 : point.y < 0.67 ? 1 : 2
        let column = point.x < 0.33 ? 0 : point.x < 0.67 ? 1 : 2
        let region = [
            L10n.t("왼쪽 위", "Upper left"), L10n.t("위쪽 중앙", "Top center"), L10n.t("오른쪽 위", "Upper right"),
            L10n.t("왼쪽 가운데", "Middle left"), L10n.t("가운데", "Center"), L10n.t("오른쪽 가운데", "Middle right"),
            L10n.t("왼쪽 아래", "Lower left"), L10n.t("아래쪽 중앙", "Bottom center"), L10n.t("오른쪽 아래", "Lower right")
        ][row * 3 + column]
        let percent = Int((point.y * 100).rounded())
        return L10n.t("화면 \(region), 위에서 \(percent)퍼센트 지점에 있어요.",
                      "\(region), \(percent) percent from the top.")
    }

    /// Approximate AssistiveTouch movement at board speed 9, starting from the top-left stop.
    static func displacement(to point: CGPoint, size: CGSize, gain: CGFloat) -> (x: Int, y: Int)? {
        guard (0...1).contains(point.x), (0...1).contains(point.y),
              (0.4...1.4).contains(gain), (300...700).contains(size.width),
              (600...1400).contains(size.height), size.height > size.width else { return nil }
        let x = (point.x * size.width - 47) / gain
        let y = point.y * size.height / gain
        guard abs(x) <= 4000, abs(y) <= 4000 else { return nil }
        return (Int(x.rounded()), Int(y.rounded()))
    }

    enum LiveCommand: Equatable {
        case find(String)
        case move(Int, Int)
        case stop

        static func parse(_ input: String) -> LiveCommand? {
            guard input.count <= 80, input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
            let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "!?。.,"))
            var key = normalize(text)
            if key.hasPrefix("move ") { key = String(key.dropFirst(5)) }
            if ["stop", "stop pointer", "멈춰", "중지", "그만"].contains(key) { return .stop }
            let words = key.split(separator: " ")
            guard !words.isEmpty else { return nil }
            let directions = [
                "left": (-1, 0), "right": (1, 0), "up": (0, -1), "down": (0, 1),
                "왼쪽": (-1, 0), "오른쪽": (1, 0), "위": (0, -1), "아래": (0, 1),
                "왼쪽으로": (-1, 0), "오른쪽으로": (1, 0), "위로": (0, -1), "아래로": (0, 1)
            ]
            if let vector = directions[String(words[0])] {
                let step = words.count == 1 ? 36 : Int(words[1]) ?? 0
                guard words.count <= 2, (1...240).contains(step) else { return nil }
                return .move(vector.0 * step, vector.1 * step)
            }
            let label: String
            if key.hasPrefix("find ") || key.hasPrefix("찾기 ") {
                label = words.dropFirst().joined(separator: " ")
            } else if key.hasSuffix(" 찾아줘") {
                label = words.dropLast().joined(separator: " ")
            } else {
                label = text
            }
            guard accepts(label), !["click", "tap", "클릭", "눌러", "확인"].contains(normalize(label)) else { return nil }
            return .find(label)
        }
    }

    /// Bounded relative motion. Keep only one accumulated vector behind the board's current packet.
    struct MotionBuffer {
        private var dx = 0.0, dy = 0.0
        private var updated = ContinuousClock.now

        mutating func add(_ delta: CGSize, gain: CGFloat, at now: ContinuousClock.Instant = .now) {
            guard delta.width.isFinite, delta.height.isFinite, (0.4...1.4).contains(gain) else { return }
            if updated.duration(to: now) > .milliseconds(150) { dx = 0; dy = 0 }
            updated = now
            dx = min(96, max(-96, dx + Double(delta.width / gain)))
            dy = min(96, max(-96, dy + Double(delta.height / gain)))
        }

        mutating func take(at now: ContinuousClock.Instant = .now) -> (x: Int, y: Int)? {
            guard updated.duration(to: now) <= .milliseconds(150) else {
                dx = 0
                dy = 0
                return nil
            }
            let x = Int(dx.rounded()), y = Int(dy.rounded())
            dx -= Double(x)
            dy -= Double(y)
            return x == 0 && y == 0 ? nil : (x, y)
        }
    }

    /// A single physical-button request can reserve this window. It cannot survive relaunch.
    struct ClickWindow {
        private(set) var ticket: UUID?
        private(set) var spent = false
        let target: CGPoint
        let opened: ContinuousClock.Instant

        init(target: CGPoint, opened: ContinuousClock.Instant = .now) {
            self.target = target
            self.opened = opened
        }

        mutating func reserve(at now: ContinuousClock.Instant = .now) -> UUID? {
            guard ticket == nil, now >= opened, opened.duration(to: now) < .seconds(8) else { return nil }
            let id = UUID()
            ticket = id
            return id
        }

        mutating func consume(ticket id: UUID, recheck: Decision, fresh: Bool,
                              at now: ContinuousClock.Instant = .now) -> Bool {
            guard ticket == id, !spent else { return false }
            spent = true
            guard fresh, now >= opened, opened.duration(to: now) < .seconds(8),
                  case .target(let current) = recheck else { return false }
            return abs(target.x - current.x) <= 0.008 && abs(target.y - current.y) <= 0.004
        }
    }
}
