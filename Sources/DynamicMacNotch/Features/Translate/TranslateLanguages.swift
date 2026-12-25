import Foundation
import AppKit
import NaturalLanguage

/// 번역 언어 목록·이름·감지. 엔진은 macOS의 Translation(Mac 안에서 번역, macOS 15 이상)을 쓰는 번역 도우미(TranslateEngine).
/// 코드는 `Locale.Language`의 짧은 식별자를 쓴다 ("ko", "en", "zh"(간체), "zh-TW"(번체)).
enum TranslateLanguages {
    /// 앱 안에서 번역 결과를 받을 수 있는지 (translationTask는 macOS 15부터)
    static var isAvailable: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }

    /// 입력 언어의 '언어 감지'
    static let auto = "auto"

    /// 시스템 목록을 받기 전에 쓰는 목록 (macOS 27 기준). 지역 변형(en-GB 등)은 하나로 묶는다.
    static let fallback = ["ko", "en", "ja", "zh", "zh-TW", "fr", "de", "es", "it", "pt", "ru", "ar", "hi", "id",
                           "ms", "nl", "pl", "sv", "da", "fi", "nb", "th", "tr", "uk", "vi", "he"]

    /// 시스템이 지원하는 언어 (한 번 받아 둔다)
    private(set) static var supported: [String] = fallback

    /// 시스템 목록을 받아 지역 변형을 묶는다. 중국어만 간체(zh)·번체(zh-TW)를 따로 둔다. (번역 도우미가 읽는다)
    @MainActor
    static func load() async {
        guard isAvailable, let all = await TranslateEngine.shared.languages() else { return }
        let list = normalize(all)
        if !list.isEmpty { supported = list }
    }

    static func normalize(_ identifiers: [String]) -> [String] {
        var out: [String] = []
        for id in identifiers {
            guard let code = code(for: id), !out.contains(code) else { continue }
            out.append(code)
        }
        return out
    }

    /// 아무 식별자(시스템·NaturalLanguage)를 이 앱의 코드로. 모르는 것은 nil.
    static func code(for identifier: String) -> String? {
        let id = identifier.replacingOccurrences(of: "_", with: "-")
        let lang = Locale.Language(identifier: id)
        guard let base = lang.languageCode?.identifier, !base.isEmpty else { return nil }
        if base == "zh" {
            let script = lang.script?.identifier
            let region = lang.region?.identifier
            if script == "Hant" || region == "TW" || region == "HK" || region == "MO" { return "zh-TW" }
            return "zh"
        }
        if base == "no" || base == "nn" { return "nb" }
        return base
    }

    /// 화면에 보일 이름 (앱 언어로)
    static func name(_ code: String) -> String {
        if code == auto { return T("언어 감지", "Detect Language") }
        if code == "zh" { return T("중국어(간체)", "Chinese (Simplified)") }
        if code == "zh-TW" { return T("중국어(번체)", "Chinese (Traditional)") }
        let locale = Locale(identifier: L10n.isEnglish ? "en" : "ko")
        return locale.localizedString(forLanguageCode: code) ?? code
    }

    /// 화면 이름 순 정렬
    static func sortedByName(_ codes: [String]) -> [String] {
        codes.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }

    /// 언어를 내려받거나 지우는 곳: 시스템 설정 → 일반 → 언어 및 지역 (번역 언어)
    static func openSystemLanguages() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") { NSWorkspace.shared.open(url) }
    }

    // MARK: - 감지 (Mac 안의 NaturalLanguage, 네트워크·요금 없음)

    /// 가장 그럴듯한 언어와 확신도. 지원하지 않는 언어면 nil.
    static func detect(_ text: String, among codes: [String]? = nil) -> (code: String, confidence: Double)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(trimmed.prefix(2000)))
        guard let best = recognizer.languageHypotheses(withMaximum: 1).max(by: { $0.value < $1.value }),
              let code = code(for: best.key.rawValue), (codes ?? supported).contains(code) else { return nil }
        return (code, best.value)
    }

    /// "입력 언어 바꾸기"를 띄울 만큼 확실하게 다른 언어인지
    static func mismatch(_ text: String, chosen: String) -> String? {
        guard chosen != auto, text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 8,
              let found = detect(text), found.confidence >= 0.8, found.code != chosen else { return nil }
        return found.code
    }

    // MARK: - 설치 상태

    enum Status: Equatable { case installed, needsDownload, unsupported }

    #if DEV
    @MainActor
    static func status(from source: String, to target: String) async -> Status {
        await TranslateEngine.shared.status(from: source, to: target)
    }
    #endif
}
