#if DEV
import Foundation

/// 개발용 점검: `--translate-probe`. 임시 폴더와 따로 둔 설정으로 저장·삭제 규칙을 확인한다 (사용자의 번역·설정은 건드리지 않음).
enum TranslateProbe {
    static func runIfRequested() {
        guard CommandLine.arguments.contains("--translate-probe") else { return }
        var checks = 0, failures: [String] = []
        func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { failures.append(what) } }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dmn-translate-probe-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        var n = 0
        func make(_ policy: TranslatePolicy) -> (TranslateStore, URL, UserDefaults, String) {
            n += 1
            let folder = root.appendingPathComponent("\(n)")
            let suite = "dmn.translate.probe.\(UUID().uuidString)"
            let d = UserDefaults(suiteName: suite)!
            d.set("ko", forKey: "translateSource")
            d.set("en", forKey: "translateTarget")
            let box = PolicyBox(policy)
            return (TranslateStore(folder: folder, defaults: d, policy: { box.value }), folder, d, suite)
        }
        func saved(_ folder: URL) -> Int { TranslateStore.storedUsage(folder: folder).count }
        /// 번역이 끝난 것처럼 (엔진 없이)
        func translated(_ s: TranslateStore, _ text: String, _ result: String) {
            s.setInput(text)
            s.translateForProbe(result)
        }

        // 언어 코드
        check(TranslateLanguages.code(for: "zh-Hans") == "zh" && TranslateLanguages.code(for: "zh-Hant") == "zh-TW"
              && TranslateLanguages.code(for: "zh-HK") == "zh-TW" && TranslateLanguages.code(for: "en-GB") == "en"
              && TranslateLanguages.code(for: "pt-PT") == "pt" && TranslateLanguages.code(for: "no") == "nb", "language codes")
        check(TranslateLanguages.normalize(["en", "en-GB", "zh", "zh-TW", "zh-HK", "ko"]) == ["en", "zh", "zh-TW", "ko"], "variants grouped")
        check(TranslateLanguages.detect("안녕하세요. 오늘 날씨가 정말 좋네요.")?.code == "ko", "detect Korean")
        check(TranslateLanguages.detect("The weather is really nice today, isn't it?")?.code == "en", "detect English")
        check(TranslateLanguages.mismatch("今日はとても良い天気ですね。散歩に行きましょう。", chosen: "ko") == "ja", "mismatch → Japanese")
        check(TranslateLanguages.mismatch("안녕", chosen: "en") == nil, "too short → no suggestion")
        check(TranslateLanguages.mismatch("오늘 회의는 세 시에 시작합니다.", chosen: "ko") == nil, "same language → no suggestion")
        check(TranslateLanguages.name("ko").isEmpty == false && TranslateLanguages.name("auto") != "auto", "names")

        // 기본: 화면에만, ＋새 번역에서 저장
        do {
            let (s, folder, _, suite) = make(TranslatePolicy())
            translated(s, "안녕하세요 여러분", "Hello everyone")
            check(saved(folder) == 0 && s.entryID == nil, "default: translate doesn't save")
            s.startNew()
            check(saved(folder) == 1 && s.input.isEmpty && s.output.isEmpty, "default: new saves and clears")
            s.startNew()
            check(saved(folder) == 1, "default: empty screen isn't saved")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // 기본 + 새 번역 때 삭제
        do {
            let (s, folder, _, suite) = make(TranslatePolicy(discardOnNew: true))
            translated(s, "버릴 번역", "Throw away")
            s.startNew()
            check(saved(folder) == 0 && s.input.isEmpty, "discard: new doesn't save")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // 자동 저장: 번역마다 저장, 같은 번역은 갱신
        do {
            let (s, folder, _, suite) = make(TranslatePolicy(autoSave: true))
            translated(s, "첫 번째 문장", "First sentence")
            let id = s.entryID
            check(saved(folder) == 1 && id != nil, "auto-save: saved on translate")
            translated(s, "첫 번째 문장입니다", "It's the first sentence")
            check(saved(folder) == 1 && s.entryID == id, "auto-save: same entry updated")
            s.startNew()
            check(saved(folder) == 1 && s.entryID == nil, "auto-save: new keeps the item")
            translated(s, "두 번째", "Second")
            check(saved(folder) == 2, "auto-save: second item")
            s.toggleList()
            check(s.summaries?.count == 2 && s.summaries?.first?.title == "두 번째", "list newest first")
            if let first = s.summaries?.last?.id { s.open(first) }
            check(s.input == "첫 번째 문장입니다" && s.output == "It's the first sentence" && !s.outputStale, "open from list")
            if let id = s.entryID { s.delete(id) }
            check(saved(folder) == 1 && s.entryID == nil && s.summaries?.count == 1, "delete from list")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // 자동 저장 + 새 번역 때 삭제: 방금 저장한 항목만 지운다
        do {
            let (s, folder, _, suite) = make(TranslatePolicy(autoSave: true, discardOnNew: true))
            translated(s, "남길 번역", "Keep")
            s.startNew()
            check(saved(folder) == 0, "auto-save + discard: the saved item is removed")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // 자동 삭제: 저장하지 않고, 닫은 뒤 비운다 (자동 저장이 켜져 있어도 자동 삭제가 이긴다)
        do {
            let (s, folder, _, suite) = make(TranslatePolicy(autoSave: true, discardOnNew: false, autoDelete: true, deleteAfterMinutes: 0))
            s.pageAppeared()
            translated(s, "곧 지울 번역", "Soon gone")
            s.startNew()
            check(saved(folder) == 0, "auto-delete: never saved")
            translated(s, "곧 지울 번역", "Soon gone")
            s.pageDisappeared()
            check(s.input.isEmpty && s.output.isEmpty && saved(folder) == 0, "auto-delete: immediately on close")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        do {
            let (s, _, _, suite) = make(TranslatePolicy(autoDelete: true, deleteAfterMinutes: 5))
            s.pageAppeared()
            translated(s, "5분 뒤", "In 5 minutes")
            s.pageDisappeared()
            let left = s.clearAt.map { $0.timeIntervalSinceNow } ?? 0
            check(!s.input.isEmpty && left > 290 && left <= 300, "auto-delete: scheduled 5 min after close")
            s.pageAppeared()
            check(s.clearAt == nil && !s.input.isEmpty, "auto-delete: reopening cancels")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // ⇄, 같은 언어, 오래된 번역 표시
        do {
            let (s, _, _, suite) = make(TranslatePolicy())
            translated(s, "사과", "Apple")
            s.swap()
            check(s.source == "en" && s.target == "ko" && s.input == "사과" && s.output == "Apple" && s.outputStale, "swap: languages only, output dimmed")
            s.setTarget("en")
            check(s.source == "ko" && s.target == "en", "picking the other side's language swaps")
            s.setSource("auto")
            check(!s.canSwap, "detect without a result: can't swap")
            translated(s, "감지할 문장입니다", "A sentence to detect")
            check(s.detected == "ko" && s.canSwap, "detect: detected language kept")
            s.swap()
            check(s.source == "en" && s.target == "ko", "swap from detect uses the detected language")
            s.setInput("바뀐 입력")
            check(s.outputStale, "editing input dims the output")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // 길이 제한
        do {
            let (s, _, _, suite) = make(TranslatePolicy())
            s.setInput(String(repeating: "가", count: TranslateStore.maxLength))
            check(s.canTranslate, "5,000 characters ok")
            s.setInput(String(repeating: "가", count: TranslateStore.maxLength + 1))
            check(!s.canTranslate && s.tooLong, "5,001 characters blocked")
            UserDefaults().removePersistentDomain(forName: suite)
        }
        // 200개 한도
        do {
            let (s, folder, _, suite) = make(TranslatePolicy(autoSave: true))
            for i in 0..<(TranslateStore.maxSaved + 3) {
                s.startNew()
                translated(s, "문장 \(i)", "Sentence \(i)")
            }
            check(saved(folder) == TranslateStore.maxSaved, "keeps at most 200")
            let mode = (try? FileManager.default.attributesOfItem(atPath: folder.path))?[.posixPermissions] as? Int
            check(mode == 0o700, "folder is private (0700)")
            UserDefaults().removePersistentDomain(forName: suite)
        }

        print("translate checks=\(checks) failures=\(failures.count) available=\(TranslateLanguages.isAvailable)")
        failures.forEach { print("  FAIL", $0) }
        exit(failures.isEmpty ? 0 : 1)
    }

    private final class PolicyBox {
        var value: TranslatePolicy
        init(_ value: TranslatePolicy) { self.value = value }
    }
}

extension TranslateStore {
    /// 점검용: 엔진 없이 지금 입력을 번역한 것처럼 끝낸다
    func translateForProbe(_ result: String) {
        let from = source == TranslateLanguages.auto ? (TranslateLanguages.detect(input)?.code ?? "ko") : source
        finishForProbe(TranslateRequest(text: input, source: from, target: target), result: result)
    }
}
#endif
