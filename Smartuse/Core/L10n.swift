import Foundation

enum L10n {
    static let key = "smartuseLanguage"
    static var english: Bool {
        switch UserDefaults.standard.string(forKey: key) {
        case "en": return true
        case "ko": return false
        default:
            return !((Bundle.main.preferredLocalizations.first ?? "en").hasPrefix("ko"))
        }
    }
    static var speechID: String { english ? "en-US" : "ko-KR" }
    static var locale: Locale { Locale(identifier: speechID) }
    static func t(_ ko: String, _ en: String) -> String { english ? en : ko }
}
