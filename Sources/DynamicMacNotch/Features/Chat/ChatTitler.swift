import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 채팅 제목 요약. 첫 질문·답변이 끝나면 Mac 안의 Apple Intelligence 모델(macOS 26 이상)로 짧은 제목을 짓는다.
///
/// - 대화는 Mac 밖으로 나가지 않고, 채팅 서비스(API 키·구독)에 요청을 더 보내지 않는다 (비용 없음).
/// - 모델을 쓸 수 없으면(macOS 26 미만, Apple Intelligence 꺼짐·미지원 기기·준비 중) 첫 질문의 첫 줄 제목을 그대로 둔다.
/// - FoundationModels는 약하게 연결한다(scripts/build.sh) — macOS 14·15에서도 앱이 뜬다.
enum ChatTitler {
    /// 제목 최대 글자 수 (목록 한 줄)
    static let maxLength = 30

    /// 요약한 제목. 쓸 수 없거나 실패하면 nil.
    static func summarize(question: String, answer: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            let session = LanguageModelSession(instructions: instructions)
            let prompt = "질문:\n\(question.prefix(800))\n\n답변 앞부분:\n\(answer.prefix(600))"
            guard let response = try? await session.respond(to: prompt, options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 40))
            else { return nil }
            return clean(response.content)
        }
        #endif
        return nil
    }

    /// 지금 이 Mac에서 쓸 수 있는지 (점검용)
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    private static let instructions = """
    You name chat conversations. Read the user's question and the start of the answer, then reply with only a short title \
    that summarizes the topic: a noun phrase of 2 to 6 words, at most 20 characters. Write it in the same language as the question. \
    No quotes, no ending punctuation, no emoji, no prefix like "Title:".
    """

    /// 모델 답을 한 줄 제목으로 다듬는다. 쓸 만하지 않으면 nil.
    static func clean(_ raw: String) -> String? {
        var line = raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        line = line.trimmingCharacters(in: .whitespaces)
        for prefix in ["Title:", "title:", "제목:", "제목 :"] where line.hasPrefix(prefix) {
            line = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        line = line.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’「」『』*#`").union(.whitespaces))
        while let last = line.last, ".。!?！？:".contains(last) { line.removeLast() }
        line = line.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return nil }
        return String(line.prefix(maxLength))
    }
}

#if DEV
/// 개발용: `--title-probe` 제목 다듬기 규칙과, 이 Mac에서 기기 안 모델로 제목을 지어 보기 (시험 문장만 쓴다)
enum ChatTitleProbe {
    static func runIfRequested() {
        guard CommandLine.arguments.contains("--title-probe") else { return }
        var checks = 0, failures: [String] = []
        func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { failures.append(what) } }
        check(ChatTitler.clean("\"맥북 배터리 관리\"") == "맥북 배터리 관리", "quotes removed")
        check(ChatTitler.clean("Title: Swift async basics.") == "Swift async basics", "prefix and period removed")
        check(ChatTitler.clean("제목: 파이썬 리스트 정렬\n설명은…") == "파이썬 리스트 정렬", "first line only")
        check(ChatTitler.clean("  \n") == nil, "empty → nil")
        check(ChatTitler.clean(String(repeating: "가", count: 50))?.count == ChatTitler.maxLength, "length limit")
        print("title checks=\(checks) failures=\(failures.count) model=\(ChatTitler.isAvailable ? "available" : "unavailable")")
        failures.forEach { print("  FAIL", $0) }
        if ChatTitler.isAvailable {
            let samples = [("맥북에서 배터리 사이클 수를 확인하려면 어떻게 해야 해? 그리고 몇 번이면 교체해야 하는지도 알려줘",
                            "시스템 정보 → 전원에서 사이클 수를 볼 수 있습니다. 애플은 1000회를 기준으로 봅니다."),
                           ("How do I sort a list of dictionaries by a key in Python?",
                            "Use sorted(items, key=lambda d: d['name']) or itemgetter.")]
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                for (q, a) in samples {
                    let start = Date()
                    let title = await ChatTitler.summarize(question: q, answer: a)
                    print("sample → \(title ?? "nil") (\(String(format: "%.2f", Date().timeIntervalSince(start)))s)")
                }
                done.signal()
            }
            done.wait()
        }
        exit(failures.isEmpty ? 0 : 1)
    }
}
#endif
