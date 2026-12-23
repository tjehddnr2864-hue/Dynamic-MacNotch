import AppKit
import Foundation

/// 저장된 번역 하나 (파일 하나)
struct TranslationRecord: Codable, Equatable, Identifiable {
    var id: UUID
    var input: String
    var output: String
    /// 실제 입력 언어 (감지했으면 감지한 언어)
    var source: String
    var target: String
    /// 입력 언어를 '언어 감지'로 두었는지
    var auto: Bool
    var updated: Date
}

/// 목록에 보일 요약
struct TranslationSummary: Identifiable, Equatable {
    var id: UUID
    var title: String
    var pair: String
    var updated: Date
}

/// 저장·삭제 규칙에 쓰는 설정 (시험에서는 따로 넣는다)
struct TranslatePolicy: Equatable {
    var autoSave = false
    var discardOnNew = false
    var autoDelete = false
    /// 자동 삭제까지(분). 0 = 즉시
    var deleteAfterMinutes = 5.0
    var reopenFresh = false

    /// 자동 저장과 자동 삭제는 함께 켜지지 않는다 (자동 삭제가 이긴다)
    var saves: Bool { autoSave && !autoDelete }
    var discards: Bool { discardOnNew && !autoDelete }

    static func current(_ s: AppSettings = .shared) -> TranslatePolicy {
        TranslatePolicy(autoSave: s.translateAutoSave, discardOnNew: s.translateDiscardOnNew, autoDelete: s.translateAutoDelete,
                        deleteAfterMinutes: s.translateDeleteAfter, reopenFresh: s.translateReopen == .fresh)
    }
}

/// 번역 요청 (화면의 translationTask가 받아 실행한다)
struct TranslateRequest: Equatable {
    var id = UUID()
    var text: String
    var source: String
    var target: String
}

/// 번역 페이지 상태와 저장 규칙.
/// - 기본: 번역은 화면에만. ＋새 번역을 누르면 지금 번역을 목록에 저장하고 비운다.
/// - 자동 저장: 번역할 때마다 저장(같은 번역은 갱신). 자동 삭제: 저장하지 않고, 페이지를 닫은 뒤 정한 시간이 지나면 비운다.
/// 글은 Mac 안에서 번역하며 이 앱이 네트워크로 보내지 않는다.
final class TranslateStore: ObservableObject {
    enum Phase: Equatable {
        case idle, translating
        case needsDownload
        case failed(String)
    }

    static let maxLength = 5000
    static let countFrom = 4000
    static let maxSaved = 200

    @Published private(set) var input = ""
    @Published private(set) var output = ""
    /// 입력·언어가 바뀌어 지금 번역이 입력과 맞지 않음
    @Published private(set) var outputStale = false
    @Published private(set) var source: String
    @Published private(set) var target: String
    /// '언어 감지'로 번역했을 때 감지한 언어
    @Published private(set) var detected: String?
    /// 고른 입력 언어와 실제 입력이 다를 때 권할 언어
    @Published private(set) var suggestion: String?
    @Published private(set) var phase = Phase.idle
    /// 기다리는 요청 (중지하면 nil이 되어 늦게 온 결과를 버린다)
    private var request: TranslateRequest?
    @Published private(set) var recent: [String]
    @Published var showList = false
    @Published private(set) var summaries: [TranslationSummary]?
    /// 지금 화면이 저장된 번역이면 그 id
    @Published private(set) var entryID: UUID?

    private let folder: URL
    private let defaults: UserDefaults
    private let policy: () -> TranslatePolicy
    /// 같은 글·언어를 다시 누르면 번역하지 않는다
    private var lastDone: TranslateRequest?
    private var suggestWork: DispatchWorkItem?
    private var clearWork: DispatchWorkItem?
    /// 자동 삭제 예정 시각 (시험용)
    private(set) var clearAt: Date?
    private var pageVisible = false
    /// 점검(시험 폴더)에서는 번역 도우미를 띄우지 않는다
    private let isProbe: Bool
    private var everShown = false

    private static let sourceKey = "translateSource"
    private static let targetKey = "translateTarget"
    private static let recentKey = "translateRecent"
    private static let currentKey = "translateCurrentID"

    static var defaultFolder: URL {
        #if DEV
        if let dir = ProcessInfo.processInfo.environment["DMN_TRANSLATE_DIR"] { return URL(fileURLWithPath: dir, isDirectory: true) }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DynamicMacNotch/Translations", isDirectory: true)
    }

    /// 화면 상태(언어·최근 언어·마지막 번역)를 두는 곳. 개발 시험(DMN_TRANSLATE_DIR)에서는 사용자의 값을 건드리지 않게 따로 둔다.
    static var defaultDefaults: UserDefaults {
        #if DEV
        if ProcessInfo.processInfo.environment["DMN_TRANSLATE_DIR"] != nil, let d = UserDefaults(suiteName: "dmn.translate.devtest") { return d }
        #endif
        return .standard
    }

    init(folder: URL = TranslateStore.defaultFolder, defaults: UserDefaults = TranslateStore.defaultDefaults,
         policy: @escaping () -> TranslatePolicy = { TranslatePolicy.current() }) {
        self.folder = folder
        self.defaults = defaults
        self.policy = policy
        isProbe = folder != TranslateStore.defaultFolder
        let system = Locale.preferredLanguages.first.flatMap(TranslateLanguages.code(for:)) ?? "ko"
        source = defaults.string(forKey: Self.sourceKey) ?? TranslateLanguages.auto
        target = defaults.string(forKey: Self.targetKey) ?? (system == "en" ? "ko" : "en")
        recent = defaults.stringArray(forKey: Self.recentKey) ?? []
    }

    /// 마지막 저장이 실패했는지 (디스크 부족 등)
    private(set) var saveFailed = false

    var isEmpty: Bool { input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && output.isEmpty }
    var tooLong: Bool { input.count > Self.maxLength }
    var canTranslate: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !tooLong && phase != .translating }
    /// ⇄를 누를 수 있는지 (언어 감지인데 감지된 언어가 없으면 못 바꾼다)
    var canSwap: Bool { source != TranslateLanguages.auto || detected != nil }

    // MARK: - 페이지 열림·닫힘

    func pageAppeared() {
        pageVisible = true
        clearWork?.cancel()
        clearWork = nil
        clearAt = nil
        if !everShown {
            everShown = true
            // 앱을 다시 켠 뒤 처음: 마지막으로 저장한 번역에서 시작
            if !policy().reopenFresh, !policy().autoDelete, isEmpty,
               let id = defaults.string(forKey: Self.currentKey).flatMap(UUID.init), let r = read(id) {
                load(r)
            }
        } else if policy().reopenFresh, !isEmpty {
            startNew()
        }
        if showList { reloadList() }
        if TranslateLanguages.isAvailable, !isProbe {
            TranslateEngine.shared.warmUp()
            Task { @MainActor in await TranslateLanguages.load() }
        }
    }

    func pageDisappeared() {
        pageVisible = false
        if phase == .translating { cancel() }
        summaries = nil
        if !isProbe { TranslateEngine.shared.stopSoon() }
        let p = policy()
        guard p.autoDelete, !isEmpty else { return }
        if p.deleteAfterMinutes <= 0 {
            clearScreen()
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.pageVisible else { return }
            self.clearScreen()
            self.clearWork = nil
            self.clearAt = nil
        }
        clearWork = work
        clearAt = Date().addingTimeInterval(p.deleteAfterMinutes * 60)
        DispatchQueue.main.asyncAfter(deadline: .now() + p.deleteAfterMinutes * 60, execute: work)
    }

    // MARK: - 편집

    func setInput(_ text: String) {
        guard text != input else { return }
        input = text
        if !output.isEmpty { outputStale = true }
        if case .failed = phase { phase = .idle }
        if phase == .needsDownload { phase = .idle }
        scheduleSuggestion()
    }

    func clearInput() {
        input = ""
        output = ""
        outputStale = false
        detected = nil
        suggestion = nil
        entryID = nil
        lastDone = nil
        saveFailed = false
        if phase != .translating { phase = .idle }
    }

    func setSource(_ code: String) {
        guard code != source else { return }
        if code == target { target = source == TranslateLanguages.auto ? (detected ?? fallbackOther(code)) : source }
        source = code
        if code != TranslateLanguages.auto { detected = nil }   // 감지 결과는 '언어 감지'일 때만 보인다
        languagesChanged()
        if code != TranslateLanguages.auto { remember(code) }
    }

    func setTarget(_ code: String) {
        guard code != target, code != TranslateLanguages.auto else { return }
        if code == source { source = target }
        else if source == TranslateLanguages.auto, code == detected { detected = nil }
        target = code
        languagesChanged()
        remember(code)
    }

    /// ⇄: 두 언어만 맞바꾼다 (글은 그대로)
    func swap() {
        guard canSwap else { return }
        let from = source == TranslateLanguages.auto ? (detected ?? source) : source
        source = target
        target = from
        detected = nil
        languagesChanged()
    }

    /// "입력 언어 바꾸기: ○○" (번역은 하지 않는다)
    func acceptSuggestion() {
        guard let code = suggestion else { return }
        setSource(code)
        suggestion = nil
    }

    private func languagesChanged() {
        defaults.set(source, forKey: Self.sourceKey)
        defaults.set(target, forKey: Self.targetKey)
        if !output.isEmpty { outputStale = true }
        if phase == .needsDownload { phase = .idle }
        if case .failed = phase { phase = .idle }
        scheduleSuggestion(delay: 0)
    }

    private func fallbackOther(_ code: String) -> String { code == "en" ? "ko" : "en" }

    private func remember(_ code: String) {
        recent = Array(([code] + recent.filter { $0 != code }).prefix(3))
        defaults.set(recent, forKey: Self.recentKey)
    }

    private func scheduleSuggestion(delay: TimeInterval = 0.5) {
        suggestWork?.cancel()
        guard source != TranslateLanguages.auto else { suggestion = nil; return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.suggestion = TranslateLanguages.mismatch(self.input, chosen: self.source).flatMap { $0 == self.target ? nil : $0 }
        }
        suggestWork = work
        if delay == 0 { work.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) }
    }

    // MARK: - 번역

    /// 번역 버튼·⌘↩
    func translate() {
        let text = input
        guard canTranslate else { return }
        var from = source
        if from == TranslateLanguages.auto {
            guard let found = TranslateLanguages.detect(text) else {
                phase = .failed(T("입력 언어를 알 수 없습니다. 입력 언어를 골라 주세요.", "Couldn't detect the language. Choose one."))
                return
            }
            from = found.code
        }
        if from == target {
            phase = .failed(T("입력 언어와 번역 언어가 같습니다.", "The two languages are the same."))
            return
        }
        let req = TranslateRequest(text: text, source: from, target: target)
        // 같은 글·같은 언어면 다시 번역하지 않는다
        if let done = lastDone, done.text == text, done.source == from, done.target == target, !output.isEmpty {
            outputStale = false
            detected = source == TranslateLanguages.auto ? from : nil
            phase = .idle
            return
        }
        phase = .translating
        request = req
        Task { @MainActor [weak self] in
            let result = await TranslateEngine.shared.translate(req.text, from: req.source, to: req.target)
            guard let self else { return }
            switch result {
            case .text(let text): self.finish(req.id, text: text)
            case .needsDownload:
                guard self.request?.id == req.id else { return }
                self.request = nil
                self.phase = .needsDownload
            case .unsupported: self.fail(req.id, message: T("이 언어 조합은 번역할 수 없습니다.", "This language pair isn't supported."))
            case .failed: self.fail(req.id, message: T("번역하지 못했습니다. 다시 시도해 주세요.", "Couldn't translate. Try again."))
            }
        }
    }

    func finish(_ id: UUID, text result: String) {
        guard let req = request, req.id == id else { return }
        request = nil
        phase = .idle
        output = result
        outputStale = input != req.text
        detected = source == TranslateLanguages.auto ? req.source : nil
        lastDone = req
        if policy().saves, !saveCurrent() { showSaveFailure() }
    }

    func fail(_ id: UUID, message: String?) {
        guard let req = request, req.id == id else { return }
        request = nil
        phase = message.map(Phase.failed) ?? .idle
    }

    func cancel() {
        request = nil
        if phase == .translating { phase = .idle }
    }

    // MARK: - 새 번역·목록

    /// ＋새 번역
    func startNew() {
        let p = policy()
        if p.autoDelete {
            // 저장하지 않고 비운다
        } else if p.discards {
            // 지금 번역은 버린다. 자동 저장으로 방금 저장된 그 항목도 지운다.
            if p.saves, let id = entryID { remove(id) }
        } else if !p.saves || saveFailed, !saveCurrent() {
            showSaveFailure()   // 저장하지 못한 번역은 지우지 않는다
            return
        }
        clearScreen()
    }

    private func clearScreen() {
        clearInput()
        cancel()
        defaults.removeObject(forKey: Self.currentKey)
    }

    func open(_ id: UUID) {
        guard id != entryID else { return }
        let p = policy()
        // 기본: 다른 번역을 열기 전에 지금 번역을 목록에 남긴다
        if !p.saves || saveFailed, !p.autoDelete, !p.discards, !saveCurrent() {
            showSaveFailure()
            return
        }
        guard let r = read(id) else { reloadList(); return }
        load(r)
    }

    func delete(_ id: UUID) {
        remove(id)
        if entryID == id { entryID = nil; defaults.removeObject(forKey: Self.currentKey) }
        reloadList()
    }

    func toggleList() {
        showList.toggle()
        if showList { reloadList() } else { summaries = nil }
    }

    /// 설정 창에서 모두 지웠을 때
    func storedCleared() {
        entryID = nil
        defaults.removeObject(forKey: Self.currentKey)
        if showList { reloadList() }
    }

    private func load(_ r: TranslationRecord) {
        cancel()
        saveFailed = false
        input = r.input
        output = r.output
        outputStale = false
        source = r.auto ? TranslateLanguages.auto : r.source
        target = r.target
        detected = r.auto ? r.source : nil
        suggestion = nil
        phase = .idle
        entryID = r.id
        lastDone = TranslateRequest(text: r.input, source: r.source, target: r.target)
        defaults.set(source, forKey: Self.sourceKey)
        defaults.set(target, forKey: Self.targetKey)
        defaults.set(r.id.uuidString, forKey: Self.currentKey)
    }

    // MARK: - 파일

    /// 지금 화면의 번역을 저장한다 (입력·번역이 다 있을 때만)
    /// 반환: 잃을 번역이 없는지 (저장했거나 저장할 것이 없음)
    @discardableResult
    private func saveCurrent() -> Bool {
        // 실제로 번역한 글을 저장한다 (번역 뒤 입력을 고쳤어도 짝이 맞게)
        guard let done = lastDone, !done.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !output.isEmpty else { return true }
        if let id = entryID, let old = read(id), old.input == done.text, old.output == output,
           old.source == done.source, old.target == done.target { return true }   // 바뀐 것이 없으면 쓰지 않는다 (목록 순서 유지)
        let id = entryID ?? UUID()
        let record = TranslationRecord(id: id, input: done.text, output: output, source: done.source, target: done.target,
                                       auto: source == TranslateLanguages.auto, updated: Date())
        saveFailed = !write(record)
        guard !saveFailed else { return false }
        entryID = id
        defaults.set(id.uuidString, forKey: Self.currentKey)
        trim()
        if showList { reloadList() }
        return true
    }

    private func showSaveFailure() {
        phase = .failed(T("저장하지 못했습니다. 저장 공간을 확인해 주세요.", "Couldn't save. Check your free storage."))
    }

    private func file(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".json") }

    private func write(_ record: TranslationRecord) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let data = try? JSONEncoder().encode(record) else { return false }
        let url = file(record.id)
        guard (try? data.write(to: url, options: .atomic)) != nil else { return false }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return true
    }

    private func read(_ id: UUID) -> TranslationRecord? {
        guard let data = try? Data(contentsOf: file(id)) else { return nil }
        return try? JSONDecoder().decode(TranslationRecord.self, from: data)
    }

    private func remove(_ id: UUID) { try? FileManager.default.removeItem(at: file(id)) }

    private func records() -> [TranslationRecord] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(TranslationRecord.self, from: $0) } }
            .sorted { $0.updated > $1.updated }
    }

    /// 200개를 넘으면 오래된 것부터 지운다
    private func trim() {
        let all = records()
        guard all.count > Self.maxSaved else { return }
        for r in all[Self.maxSaved...] where r.id != entryID { remove(r.id) }
    }

    private func reloadList() {
        summaries = records().map { r in
            let first = r.input.split(whereSeparator: \.isNewline).first.map(String.init) ?? r.input
            return TranslationSummary(id: r.id, title: String(first.prefix(60)),
                                      pair: "\(TranslateLanguages.name(r.source)) → \(TranslateLanguages.name(r.target))", updated: r.updated)
        }
    }

    /// 설정 창: 저장된 번역의 개수와 크기
    static func storedUsage(folder: URL = defaultFolder) -> (count: Int, bytes: Int64) {
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
            .filter { $0.pathExtension == "json" }
        let bytes = files.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        return (files.count, bytes)
    }

    static func deleteAllStored(folder: URL = defaultFolder) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.pathExtension == "json" { try? FileManager.default.removeItem(at: f) }
    }

    // MARK: - 복사

    #if DEV
    static var testPasteboard: NSPasteboard? = ProcessInfo.processInfo.environment["DMN_TEST_PASTEBOARD"].map { NSPasteboard(name: .init($0)) }
    #endif

    static func copy(_ text: String) {
        var board = NSPasteboard.general
        #if DEV
        if let test = testPasteboard { board = test }
        #endif
        board.clearContents()
        board.setString(text, forType: .string)
    }

    #if DEV
    func finishForProbe(_ req: TranslateRequest, result: String) {
        request = req
        phase = .translating
        finish(req.id, text: result)
    }

    /// 개발용 상태 덤프
    var debugState: String {
        "input=\(input.count) output=[\(output)] stale=\(outputStale) source=\(source) target=\(target) detected=\(detected ?? "-") "
        + "suggestion=\(suggestion ?? "-") phase=\(phase) entry=\(entryID?.uuidString.prefix(8) ?? "-") saved=\(records().count) clearAt=\(clearAt.map { "\(Int($0.timeIntervalSinceNow))s" } ?? "-")"
    }
    #endif
}
