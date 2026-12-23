import AppKit

/// 저장되는 채팅 한 개 (파일 하나)
struct ChatRecord: Codable {
    struct Message: Codable {
        var role: String
        var text: String
        /// 이 질문에 붙인 파일
        var attachments: [ChatAttachment]?
        /// 이 질문에 다시 보낸 지난 파일 이름
        var reused: [String]?
    }
    var id: UUID
    var title: String
    /// 사용자가 직접 지은 이름인지 (아니면 첫 질문으로 자동으로 붙인다)
    var named: Bool
    var messages: [Message]
    var updated: Date
}

/// 목록에 보일 요약 (대화 내용은 읽어 두지 않는다)
struct ChatSummary: Identifiable, Equatable {
    var id: UUID
    var title: String
    var updated: Date
}

/// 노치 채팅. 메모처럼 채팅마다 파일 하나로 저장하고, 페이지가 보이는 동안(또는 답변을 기다리는 동안)만 메모리에 올린다.
/// 답변은 다 받은 뒤 한 번에 보여 준다. 질문 중에는 노치를 닫아도 계속 받고, 끝나면 알림으로 알린다.
/// 대기 중에는 타이머·네트워크가 돌지 않는다.
final class ChatStore: ObservableObject {
    struct Entry: Identifiable {
        let id: Int
        let role: ChatTurn.Role
        let text: String
        /// 답변의 표시용 글자 (질문은 nil)
        let rendered: NSAttributedString?
        var attachments: [ChatAttachment] = []
        var reused: [String] = []
    }

    @Published private(set) var currentID = UUID()
    @Published private(set) var title = ""
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var isStreaming = false
    @Published private(set) var error: ChatError?
    /// 마지막 답변이 출력 한도에 걸려 잘렸는지
    @Published private(set) var truncated = false
    /// 마지막 저장이 실패했는지 (디스크 부족 등). 이동안에는 대화를 메모리에서 내리거나 다른 채팅으로 바꾸지 않는다
    @Published private(set) var saveFailed = false
    @Published private(set) var showList = false
    @Published private(set) var summaries: [ChatSummary] = []
    /// 보내기 전 첨부 (입력 칸 위 칩)
    @Published private(set) var pending: [ChatAttachment] = []
    /// 처리 중인 첨부 개수
    @Published private(set) var attaching = 0
    /// 첨부를 받지 못한 이유
    @Published private(set) var attachNotice: String?
    /// 입력 중인 글. 글자마다 화면을 다시 계산하지 않도록 @Published가 아니다.
    var draft = ""
    /// 입력 칸 바깥에서 글을 바꿀 때마다 늘어난다 (입력 칸이 이때만 내용을 다시 맞춘다)
    @Published private(set) var draftRevision = 0
    /// 페이지가 안 보일 때 답변이 끝나면 불린다 (실패면 그 오류, 채팅 이름)
    var onFinishedInBackground: ((ChatError?, String) -> Void)?

    /// 대화·오류·목록을 보여 줄 큰 노치인지. 입력만 있거나 생각 중이면 작은 노치다.
    var isLarge: Bool { !isStreaming && (!entries.isEmpty || error != nil || showList) }

    private let settings = AppSettings.shared
    /// 지난 첨부를 알려 준 요청의 정보 (모델이 파일을 요청하면 같은 질문을 파일과 함께 다시 보낸다)
    private var offered: [ChatAttachment] = []
    /// 이번 질문에 실제로 파일을 보냈는지
    private var sentFiles = false
    private var named = false
    private var loaded = false
    private var nextEntryID = 0
    private var task: Task<Void, Never>?
    /// 취소한 요청의 뒤늦은 이벤트를 무시하기 위한 번호
    private var generation = 0
    private var answer = ""
    /// 페이지를 다른 디스플레이로 옮겨 열면 새 쪽이 먼저 나타날 수 있어 개수로 센다
    private var visibleCount = 0
    private var visible: Bool { visibleCount > 0 }
    private var opensAnswerNext = false
    private var unloadWork: DispatchWorkItem?
    private var titleSaveWork: DispatchWorkItem?

    /// 답변 칸의 폭 (수식을 이보다 넓게 그리지 않는다)
    private static let answerWidth: CGFloat = 330
    private static let maxContextTurns = 12
    private static let maxContextCharacters = 20_000
    /// 페이지가 닫힌 뒤 메모리에서 내리기까지
    private static let unloadDelay: TimeInterval = 5
    private static let currentKey: String = {
        #if DEV
        if ProcessInfo.processInfo.environment["DMN_CHAT_FOLDER"] != nil { return "chatCurrentID.test" }
        #endif
        return "chatCurrentID"
    }()

    static var folder: URL {
        #if DEV
        // 개발용: 시험 채팅이 실제 채팅에 섞이지 않게 다른 폴더를 쓴다
        if let path = ProcessInfo.processInfo.environment["DMN_CHAT_FOLDER"] { return URL(fileURLWithPath: path, isDirectory: true) }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DynamicMacNotch/Chats", isDirectory: true)
    }

    private static func file(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".json") }

    init() {
        DispatchQueue.global(qos: .utility).async { ChatFiles.sweep() }
    }

    // MARK: - 첨부

    /// 파일을 받아 도우미에서 처리한다. 크기·개수는 내용을 읽기 전에 확인한다.
    func attach(_ urls: [URL]) {
        attachNotice = nil
        var images = pending.filter { $0.kind == .image }.count
        var pdfs = pending.filter { $0.kind == .pdf }.count
        for url in urls {
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            guard !isDirectory.boolValue, let op = ChatFiles.classify(url) else {
                attachNotice = ChatAttachError.unsupported.message
                continue
            }
            var problem: ChatAttachError?
            switch op {
            case .image:
                if images >= ChatAttachLimit.images { problem = .tooManyImages }
                else if size > ChatAttachLimit.imageSourceBytes { problem = .imageTooLarge }
                else { images += 1 }
            case .pdf:
                if pdfs >= ChatAttachLimit.pdfs { problem = .tooManyPDFs }
                else if size > ChatAttachLimit.pdfBytes { problem = .pdfTooLarge }
                else { pdfs += 1 }
            case .word:
                if size > ChatAttachLimit.wordSourceBytes { problem = .wordTooLarge }
            case .text:
                if size > ChatAttachLimit.textBytes * 2 { problem = .textTooLarge }
            }
            if let problem {
                attachNotice = problem.message
                continue
            }
            process(op, source: url, name: url.lastPathComponent, removeSource: false)
        }
    }

    /// 클립보드의 파일·이미지를 첨부한다. 첨부로 처리했으면 true (글자는 입력 칸이 붙여 넣는다).
    func attachFromPasteboard(_ board: NSPasteboard) -> Bool {
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            attach(urls)
            return true
        }
        guard board.availableType(from: [.string]) == nil,
              let type = board.availableType(from: [.png, .tiff]), let data = board.data(forType: type) else { return false }
        attachNotice = nil
        guard pending.filter({ $0.kind == .image }).count < ChatAttachLimit.images else {
            attachNotice = ChatAttachError.tooManyImages.message
            return true
        }
        guard Int64(data.count) <= ChatAttachLimit.imageSourceBytes else {
            attachNotice = ChatAttachError.imageTooLarge.message
            return true
        }
        let source = ChatFiles.prepare(ChatFiles.pending).appendingPathComponent(UUID().uuidString + (type == .png ? ".png" : ".tiff"))
        guard (try? data.write(to: source, options: .atomic)) != nil else { return true }
        process(.image, source: source, name: T("붙여넣은 이미지", "Pasted Image"), removeSource: true)
        return true
    }

    private func process(_ op: ChatAttachTool.Op, source: URL, name: String, removeSource: Bool) {
        attaching += 1
        let folder = ChatFiles.pending
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = ChatAttachTool.process(op, source: source, folder: folder, name: name)
            if removeSource { try? FileManager.default.removeItem(at: source) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.attaching -= 1
                switch result {
                case .success(let attachment):
                    let text = self.pending.filter { $0.kind == .text }.reduce(Int64(0)) { $0 + $1.bytes } + attachment.bytes
                    let request = self.pending.reduce(Int64(0)) { $0 + $1.requestBytes } + attachment.requestBytes
                    if attachment.kind == .text, text > ChatAttachLimit.textTotalBytes {
                        ChatFiles.remove(attachment, in: folder)
                        self.attachNotice = ChatAttachError.textTotalTooLarge.message
                    } else if request > ChatAttachLimit.requestBytes {
                        ChatFiles.remove(attachment, in: folder)
                        self.attachNotice = ChatAttachError.requestTooLarge.message
                    } else {
                        self.pending.append(attachment)
                    }
                case .failure(let error):
                    self.attachNotice = error.message
                }
            }
        }
    }

    func removePending(_ attachment: ChatAttachment) {
        pending.removeAll { $0.id == attachment.id }
        ChatFiles.remove(attachment, in: ChatFiles.pending)
        attachNotice = nil
    }

    private func clearPending() {
        for attachment in pending { ChatFiles.remove(attachment, in: ChatFiles.pending) }
        pending = []
        attachNotice = nil
    }

    // MARK: - 페이지 열림·닫힘

    func pageAppeared() {
        visibleCount += 1
        unloadWork?.cancel()
        unloadWork = nil
        let keepAnswer = opensAnswerNext
        opensAnswerNext = false
        saveTitleNow()
        if settings.chatReopen == .fresh, !keepAnswer, !isStreaming, retryFailedSave() {
            // 처음 화면: 입력 칸만. 지난 채팅은 파일에 남아 있어 목록에서 열 수 있다 (쓰던 글은 그대로 둔다)
            startEmpty()
            loaded = true
            showList = false
            summaries = []
            error = nil
            truncated = false
            return
        }
        if !loaded { loadCurrent() }
        if showList { reloadList() }
    }

    /// 답변 완료 알림을 눌러 페이지를 열 때: 설정과 상관없이 그 답변을 보여 준다
    func openAnswerNext() { opensAnswerNext = true }

    func pageDisappeared() {
        visibleCount = max(0, visibleCount - 1)
        saveTitleNow()
        retryFailedSave()
        scheduleUnload()
    }

    private func scheduleUnload() {
        unloadWork?.cancel()
        unloadWork = nil
        guard !visible, !isStreaming, loaded, !saveFailed else { return }   // 저장하지 못한 대화는 메모리에 남겨 둔다
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.visible, !self.isStreaming, !self.saveFailed else { return }
            self.loaded = false
            self.entries = []
            self.summaries = []
            self.unloadWork = nil
            Self.returnMemory()
        }
        unloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.unloadDelay, execute: work)
    }

    /// 지난 답변이 실제로 해제되게 한다. 메인 스레드의 자동 해제 풀은 다음 이벤트에야 비워지는데,
    /// 마우스·키 입력이 없으면 그때까지 렌더링한 답변과 이미지를 붙들고 있으므로 빈 이벤트를 보낸다.
    private static func returnMemory() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
                                              windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) {
                NSApp.postEvent(event, atStart: false)
            }
            MemoryTrim.soon()
            MemoryGuard.shared.checkSoon()
        }
    }

    private func loadCurrent() {
        loaded = true
        let saved = UserDefaults.standard.string(forKey: Self.currentKey).flatMap(UUID.init)
        if let record = saved.flatMap(Self.read) {
            apply(record)
        } else if !entries.isEmpty || saved != currentID {
            startEmpty()
        }
    }

    private func apply(_ record: ChatRecord) {
        currentID = record.id
        title = record.title
        named = record.named
        entries = []
        for message in record.messages {
            append(message.role == "user" ? .user : .assistant, message.text, attachments: message.attachments ?? [], reused: message.reused ?? [])
        }
    }

    private func startEmpty() {
        currentID = UUID()
        title = ""
        named = false
        entries = []
    }

    // MARK: - 보내기·중지

    func send() {
        let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isStreaming, attaching == 0, !typed.isEmpty || !pending.isEmpty else { return }
        let question = typed.isEmpty ? Self.attachmentOnlyQuestion : typed
        let service = settings.chatService
        let model = settings.chatModel(for: service).trimmingCharacters(in: .whitespaces)
        guard !model.isEmpty else {
            error = .noModel
            return
        }
        setDraft("")
        // 이번 질문의 파일을 이 채팅의 폴더로 옮기고, 지난 파일을 다시 보낼지 정한다
        let current = pending
        pending = []
        attachNotice = nil
        for attachment in current { ChatFiles.move(attachment, from: ChatFiles.pending, to: ChatFiles.folder(currentID)) }
        let earlier = entries.flatMap(\.attachments).filter { FileManager.default.fileExists(atPath: ChatFiles.folder(currentID).appendingPathComponent($0.file).path) }
        let budget = ChatAttachLimit.requestBytes - current.reduce(Int64(0)) { $0 + $1.requestBytes }
        let plan = ChatAttachPolicy.plan(question: typed, earlier: earlier, budget: budget)
        append(.user, question, attachments: current, reused: plan.direct.map(\.name))
        if !named, title.isEmpty { title = Self.automaticTitle(question) }
        offered = plan.offered
        sentFiles = !current.isEmpty || !plan.direct.isEmpty
        save()
        error = nil
        truncated = false
        startRequest(turns: contextTurns(extra: plan.direct), notice: ChatAttachPolicy.notice(plan.offered))
    }

    /// 파일만 첨부하고 글을 쓰지 않았을 때의 질문
    private static var attachmentOnlyQuestion: String { T("첨부한 파일을 봐 주세요.", "Please look at the attached file.") }

    private func startRequest(turns: [ChatTurn], notice: String?) {
        let service = settings.chatService
        let model = settings.chatModel(for: service).trimmingCharacters(in: .whitespaces)
        answer = ""
        isStreaming = true
        generation &+= 1
        let current = generation
        // 키체인 읽기는 시간이 걸릴 수 있어 메인 스레드 밖에서 한다
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let key = Self.apiKey(for: service)
            DispatchQueue.main.async {
                guard let self, self.generation == current else { return }
                guard let key, !key.isEmpty else {
                    self.fail(.missingKey)
                    return
                }
                self.task = ChatClient.stream(service: service, model: model, key: key, turns: turns, search: self.settings.chatWebSearch, notice: notice) { [weak self] event in
                    DispatchQueue.main.async { self?.handle(event, generation: current) }
                }
            }
        }
    }

    private static func apiKey(for service: ChatService) -> String? {
        ChatKeychain.read(for: service)
    }

    /// 첫 질문·답변이 끝나면 제목을 내용 요약으로 바꾼다 (Mac 안의 모델, ChatTitler). 직접 지은 이름은 건드리지 않는다.
    /// 요약이 오는 사이 사용자가 이름을 바꾸거나 다른 채팅으로 옮겨도 그 채팅의 자동 제목일 때만 바꾼다.
    private func summarizeTitleIfFirst() {
        guard !named, entries.count == 2, entries[0].role == .user, entries[1].role == .assistant else { return }
        let id = currentID, expected = title, question = entries[0].text, answer = entries[1].text
        // 요약은 메인 스레드 밖(모델)에서 하고, 결과는 메인 스레드에서 반영한다
        Task { @MainActor [weak self] in
            guard let summary = await ChatTitler.summarize(question: question, answer: answer) else { return }
            self?.applySummaryTitle(summary, id: id, expected: expected)
        }
    }

    private func applySummaryTitle(_ summary: String, id: UUID, expected: String) {
        guard summary != expected else { return }
        if id == currentID {
            guard !named, title == expected, !entries.isEmpty else { return }
            title = summary
            save()
        } else if var record = Self.read(id), !record.named, record.title == expected {
            record.title = summary
            Self.write(record)
            if let i = summaries.firstIndex(where: { $0.id == id }) { summaries[i].title = summary }
        }
    }

    private static func automaticTitle(_ question: String) -> String {
        let line = question.split(whereSeparator: \.isNewline).first.map(String.init) ?? question
        return String(line.prefix(30))
    }

    /// 지금까지 받은 답변이 있으면 남기고 멈춘다
    func stop() {
        guard isStreaming else { return }
        cancelRequest()
        isStreaming = false
        keepAnswer()
        save()
        scheduleUnload()
    }

    private func cancelRequest() {
        generation &+= 1
        task?.cancel()
        task = nil
    }

    private func handle(_ event: ChatEvent, generation: Int) {
        guard generation == self.generation else { return }
        switch event {
        case .delta(let text):
            answer += text
        case .done(let wasTruncated):
            task = nil
            if resendRequestedFiles() { return }
            answer = ChatAttachPolicy.withoutMarker(answer)
            if answer.isEmpty {
                fail(.unexpectedEnd)
                return
            }
            truncated = wasTruncated
            isStreaming = false
            keepAnswer()
            save()
            finished(nil)
            summarizeTitleIfFirst()
        case .failed(let failure):
            fail(failure)
        }
    }

    /// 모델이 지난 파일을 요청했으면 같은 질문을 파일과 함께 한 번 더 보낸다
    private func resendRequestedFiles() -> Bool {
        guard !offered.isEmpty, let numbers = ChatAttachPolicy.requested(in: answer), !entries.isEmpty else { return false }
        var chosen: [ChatAttachment] = []
        var left = ChatAttachLimit.requestBytes
        for number in Set(numbers).sorted() where number >= 1 && number <= offered.count {
            let item = offered[number - 1]
            if item.requestBytes <= left {
                chosen.append(item)
                left -= item.requestBytes
            }
        }
        offered = []   // 한 질문에 한 번만
        guard !chosen.isEmpty else { return false }
        entries[entries.count - 1].reused += chosen.map(\.name)
        sentFiles = true
        save()
        startRequest(turns: contextTurns(extra: chosen), notice: nil)
        return true
    }

    private func fail(_ failure: ChatError) {
        task = nil
        isStreaming = false
        answer = ChatAttachPolicy.withoutMarker(answer)
        if answer.isEmpty, let last = entries.last, last.role == .user {
            // 답변이 하나도 오지 않았으면 질문을 입력 칸으로 되돌려 다시 보낼 수 있게 한다 (첨부도 함께)
            entries.removeLast()
            if draft.isEmpty, last.text != Self.attachmentOnlyQuestion { setDraft(last.text) }
            for attachment in last.attachments { ChatFiles.move(attachment, from: ChatFiles.folder(currentID), to: ChatFiles.pending) }
            pending = last.attachments + pending
            if entries.isEmpty, !named { title = "" }
        } else {
            keepAnswer()
        }
        error = failure == .badRequest && sentFiles ? .attachmentRejected : failure
        save()
        finished(failure)
    }

    private func finished(_ failure: ChatError?) {
        if !visible { onFinishedInBackground?(failure, title) }
        scheduleUnload()
    }

    private func setDraft(_ text: String) {
        draft = text
        draftRevision &+= 1
    }

    private func keepAnswer() {
        answer = ChatAttachPolicy.withoutMarker(answer)
        guard !answer.isEmpty else { return }
        append(.assistant, answer)
        answer = ""
    }

    private func append(_ role: ChatTurn.Role, _ text: String, attachments: [ChatAttachment] = [], reused: [String] = []) {
        nextEntryID += 1
        entries.append(Entry(id: nextEntryID, role: role, text: text, rendered: role == .assistant ? ChatMarkdown.render(text, maxWidth: Self.answerWidth) : nil,
                             attachments: attachments, reused: reused))
    }

    /// 최근 대화만 보낸다 (비용을 줄인다). 질문으로 시작해야 한다.
    /// 파일은 마지막 질문에만 싣는다 (extra: 다시 보내기로 한 지난 파일). 지난 질문에는 이름만 남긴다.
    private func contextTurns(extra: [ChatAttachment] = []) -> [ChatTurn] {
        var turns: [ChatTurn] = []
        var characters = 0
        let folder = ChatFiles.folder(currentID)
        for (index, entry) in entries.enumerated().reversed() {
            characters += entry.text.count
            if !turns.isEmpty, turns.count >= Self.maxContextTurns || characters > Self.maxContextCharacters { break }
            if index == entries.count - 1 {
                var text = entry.text
                if !extra.isEmpty { text += "\n\n(Files attached again from earlier: " + extra.map(\.safeName).joined(separator: ", ") + ")" }
                let files = (extra + entry.attachments).map { ChatTurn.File(kind: $0.kind, name: $0.safeName, mime: $0.mime, url: folder.appendingPathComponent($0.file)) }
                turns.append(ChatTurn(role: entry.role, text: text, files: files))
            } else if entry.attachments.isEmpty {
                turns.append(ChatTurn(role: entry.role, text: entry.text))
            } else {
                turns.append(ChatTurn(role: entry.role, text: entry.text + "\n\n(Attached with this message: " + entry.attachments.map(\.safeName).joined(separator: ", ") + ")"))
            }
        }
        while turns.last?.role == .assistant { turns.removeLast() }
        return turns.reversed()
    }

    // MARK: - 이름·새 채팅·불러오기·삭제

    func setTitle(_ newTitle: String) {
        guard newTitle != title else { return }
        title = newTitle
        named = !newTitle.trimmingCharacters(in: .whitespaces).isEmpty
        titleSaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveTitleNow() }
        titleSaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func saveTitleNow() {
        guard titleSaveWork != nil else { return }
        titleSaveWork?.cancel()
        titleSaveWork = nil
        save()
    }

    func newChat() {
        guard !isStreaming else { return }
        saveTitleNow()
        guard retryFailedSave() else { return }
        startEmpty()
        error = nil
        truncated = false
        setDraft("")
        clearPending()
        UserDefaults.standard.removeObject(forKey: Self.currentKey)
    }

    func open(_ id: UUID) {
        guard !isStreaming else { return }
        showList = false
        summaries = []
        guard id != currentID else { return }
        saveTitleNow()
        guard retryFailedSave() else { return }
        guard let record = Self.read(id) else {
            reloadList()
            return
        }
        apply(record)
        error = nil
        truncated = false
        UserDefaults.standard.set(id.uuidString, forKey: Self.currentKey)
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: Self.file(id))
        try? FileManager.default.removeItem(at: ChatFiles.folder(id))
        if id == currentID, !isStreaming {
            titleSaveWork?.cancel()
            titleSaveWork = nil
            setSaveFailed(false)
            newChat()
        }
        summaries.removeAll { $0.id == id }
    }

    /// 설정에서 저장된 대화를 모두 지운 뒤 불린다. 알림은 보낸 쪽을 확인할 수 없으므로,
    /// 지금 채팅의 파일이 실제로 사라졌을 때만 메모리에서 지운다 (다른 프로그램이 알림만 보내서는 지워지지 않는다).
    func storedChatsCleared() {
        if showList { reloadList() }
        pending.removeAll { !FileManager.default.fileExists(atPath: ChatFiles.pending.appendingPathComponent($0.file).path) }
        guard !FileManager.default.fileExists(atPath: Self.file(currentID).path) else { return }
        UserDefaults.standard.removeObject(forKey: Self.currentKey)
        guard !entries.isEmpty || isStreaming else { return }
        cancelRequest()
        isStreaming = false
        answer = ""
        titleSaveWork?.cancel()
        titleSaveWork = nil
        opensAnswerNext = false
        setSaveFailed(false)
        startEmpty()
        setDraft("")
        error = nil
        truncated = false
    }

    /// 저장된 대화의 개수와 크기, 첨부 포함 (설정 화면용. 내용은 읽지 않는다)
    static func storedUsage() -> (count: Int, bytes: Int64) {
        let manager = FileManager.default
        let chats = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "json" } ?? []
        var bytes = Int64(0)
        if let all = manager.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let file as URL in all { bytes += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        }
        return (chats.count, bytes)
    }

    /// 저장된 대화와 첨부 파일을 모두 지운다
    static func deleteAllStored() {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for item in items { try? FileManager.default.removeItem(at: item) }
    }

    func toggleList() {
        showList.toggle()
        if showList { reloadList() } else { summaries = [] }
    }

    /// 파일을 모두 읽어야 하므로 메인 스레드 밖에서 한다
    private func reloadList() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let list = Self.loadSummaries()
            DispatchQueue.main.async {
                guard let self, self.showList else { return }
                self.summaries = list
            }
        }
    }

    // MARK: - 파일

    private func setSaveFailed(_ failed: Bool) {
        if saveFailed != failed { saveFailed = failed }
    }

    /// 지난 저장이 실패했으면 다시 해 본다. 반환: 잃을 대화가 없는지
    @discardableResult
    private func retryFailedSave() -> Bool {
        if saveFailed { save() }
        return !saveFailed
    }

    private func save() {
        // 질문이 없는 채팅은 남기지 않는다 (답을 못 받고 첫 질문을 되돌린 경우 포함)
        guard !entries.isEmpty else {
            try? FileManager.default.removeItem(at: Self.file(currentID))
            try? FileManager.default.removeItem(at: ChatFiles.folder(currentID))
            summaries.removeAll { $0.id == currentID }
            setSaveFailed(false)
            return
        }
        let now = Date()
        let record = ChatRecord(id: currentID, title: title, named: named,
                                messages: entries.map { .init(role: $0.role.rawValue, text: $0.text,
                                                              attachments: $0.attachments.isEmpty ? nil : $0.attachments,
                                                              reused: $0.reused.isEmpty ? nil : $0.reused) }, updated: now)
        // 내 대화이므로 폴더를 나만 읽을 수 있게 만든다
        let manager = FileManager.default
        try? manager.createDirectory(at: Self.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: Self.folder.path)   // 이미 있던 폴더도
        guard Self.write(record) else {
            setSaveFailed(true)
            return
        }
        setSaveFailed(false)
        UserDefaults.standard.set(currentID.uuidString, forKey: Self.currentKey)
        if showList {
            summaries.removeAll { $0.id == currentID }
            summaries.insert(ChatSummary(id: currentID, title: title, updated: now), at: 0)
        }
    }

    /// 지금 열려 있지 않은 채팅의 파일을 고쳐 쓴다 (권한 600 유지)
    @discardableResult
    private static func write(_ record: ChatRecord) -> Bool {
        guard let data = try? JSONEncoder().encode(record), (try? data.write(to: file(record.id), options: .atomic)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file(record.id).path)
        return true
    }

    private static func read(_ id: UUID) -> ChatRecord? {
        guard let data = try? Data(contentsOf: file(id)) else { return nil }
        return try? JSONDecoder().decode(ChatRecord.self, from: data)
    }

    private static func loadSummaries() -> [ChatSummary] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { url -> ChatSummary? in
                guard let data = try? Data(contentsOf: url), let r = try? JSONDecoder().decode(ChatRecord.self, from: data) else { return nil }
                return ChatSummary(id: r.id, title: r.title, updated: r.updated)
            }
            .sorted { $0.updated > $1.updated }
    }

    // MARK: - 알림

    /// 답변 완료 알림. 누르면 그 채팅이 열린다.
    static func finishedActivity(failure: ChatError?, title: String) -> NotchActivity {
        NotchActivity(kind: .chat, priority: ActivityPriority.info, presentation: .detail, duration: 8,
                      symbol: failure == nil ? "bubble.left.and.text.bubble.right.fill" : "exclamationmark.bubble.fill",
                      tint: failure == nil ? .blue : .orange,
                      value: failure == nil ? .check : .none,
                      title: failure == nil ? T("답변 완료", "Answer Ready") : T("답변 실패", "Answer Failed"),
                      subtitle: failure?.message ?? (title.isEmpty ? T("AI 채팅", "AI Chat") : title))
    }
}
