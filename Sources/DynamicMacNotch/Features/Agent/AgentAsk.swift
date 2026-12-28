import AppKit
import Combine
import SwiftUI

/// 코딩 에이전트가 작업 중에 묻는 것(선택 질문·실행 허락)을 노치에서 답한다.
///
/// 흐름: 에이전트의 훅이 이 앱 실행 파일을 `--agent-ask=<에이전트>`로 실행 → 그 짧은 프로세스가 질문을 파일로 남기고
/// 분산 알림으로 본 앱에 알린 뒤 답을 기다린다 → 노치에서 고르면 본 앱이 답 파일을 쓰고 알린다 → 훅이 답을 에이전트에 돌려준다.
/// 질문 내용은 알림에 싣지 않고 이 사용자만 읽을 수 있는 폴더의 파일로 주고받는다.
///
/// - Claude Code: AskUserQuestion(PreToolUse 훅이 답을 넣음, 2026-11 실제 확인)과 실행 허락(PermissionRequest 훅).
/// - Codex: 실행 허락(PermissionRequest 훅)만. 선택 질문에 답하는 훅은 없다.
/// - Claude 앱의 추천: 작업을 마치며 띄우는 다음 할 일(wrap_up 도구)을 기억해 두었다가, 끝나면(Stop) 완료 알림에서 고르게 한다.
///   Stop 훅(asyncRewake)이 뒤에서 기다리다가 고른 글을 표준 오류로 쓰고 종료 코드 2로 끝나면 쉬던 세션이 이어서 일한다.
/// - Antigravity: 선택 질문(ask_question)을 알리기만 한다. 훅으로 답할 수 없어 누르면 Antigravity가 열린다.
///
/// 답하지 않으면 원래 화면(터미널 등)에서 묻는다: 알림을 그냥 누르거나, 그 앱으로 돌아가거나, 10분이 지나면.
enum AgentAsk {
    /// 시험용 통로 (`--agent-probe`가 실행 중인 노치 앱과 섞이지 않게)
    #if DEV
    private static let channel = ProcessInfo.processInfo.environment["DMN_ASK_CHANNEL"].map { "." + $0 } ?? ""
    #else
    private static let channel = ""
    #endif
    static let requestNote = Notification.Name("com.dynamicmacnotch.app.agent-ask" + channel)
    static let ackNote = Notification.Name("com.dynamicmacnotch.app.agent-ask-ack" + channel)
    static let replyNote = Notification.Name("com.dynamicmacnotch.app.agent-ask-reply" + channel)
    static let goneNote = Notification.Name("com.dynamicmacnotch.app.agent-ask-gone" + channel)

    /// 노치에서 답을 기다리는 시간. 지나면 원래 화면에서 묻는다.
    static let waitLimit: TimeInterval = 600
    /// 훅 설정에 적는 제한 시간(초): 기다리는 시간보다 조금 길게
    static let hookTimeout = 660
    /// 본 앱이 받았다고 답할 때까지 기다리는 시간 (앱이 꺼져 있으면 바로 원래 화면으로)
    static let ackLimit: TimeInterval = 1.0

    static func source(from arguments: [String]) -> AgentSource? {
        for prefix in ["--agent-ask=", "--agent-next="] {
            if let a = arguments.first(where: { $0.hasPrefix(prefix) }) { return AgentSource(rawValue: String(a.dropFirst(prefix.count))) }
        }
        return nil
    }

    // MARK: - 작업을 마친 뒤의 추천

    /// Claude 앱이 작업을 마칠 때 다음 할 일을 띄우는 도구. 문서에 없는 도구라, 모양이 다르면 추천이 없는 것으로 본다.
    static let suggestTool = "mcp__ccd_turn__wrap_up"
    static let maxSuggestions = 4

    /// 도구 입력 {"ask": …, "actions": [{"label", "line"?, "message"?}]} → 고를 추천. 없으면 nil.
    static func suggestion(tool: String, input: [String: Any]) -> Question? {
        guard tool == suggestTool else { return nil }
        func text(_ d: [String: Any], _ key: String, _ limit: Int) -> String {
            AgentNotify.oneLine(visible((d[key] as? String ?? "").replacingOccurrences(of: "\n", with: " ")), limit: limit)
        }
        var seen = Set<String>()
        let options: [Option] = (input["actions"] as? [[String: Any]] ?? []).compactMap { a in
            let label = text(a, "label", 60)
            guard !label.isEmpty, seen.insert(label).inserted else { return nil }
            let message = (a["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return Option(label: label, detail: text(a, "line", 120), send: String((message.isEmpty ? label : message).prefix(4000)))
        }
        guard !options.isEmpty else { return nil }
        let ask = text(input, "ask", 120)
        return Question(question: ask.isEmpty ? T("다음으로 무엇을 할까요?", "What's next?") : ask, header: "", options: Array(options.prefix(maxSuggestions)), multiSelect: false)
    }

    /// 쉬던 Claude에게 전할 글. 훅으로 가는 글은 승인으로 치지 않으므로, 승인이 필요하면 다시 묻게 한다.
    static func nextMessage(_ choice: String) -> String {
        "The user picked this suggested next step in the Dynamic MacNotch notch app: \(choice)\nContinue with it. If a step needs the user's approval, ask first."
    }

    // MARK: - 앱 자체 승인 카드

    /// 실행하면 Claude 앱이 자체 카드로 승인을 묻는 도구. 그 카드에는 훅이 없어 노치에서 답할 수 없고 알리기만 한다. 반환: 무엇을 묻는지
    static func cardSubject(_ tool: String) -> String? {
        switch tool.components(separatedBy: "__").dropFirst().joined(separator: "__") {
        case "computer-use__request_access", "computer-use__request_full_control": return T("화면 제어", "Computer use")
        case "Claude_Browser__request_access": return T("사이트 접근", "Site access")
        case "ccd_directory__request_directory": return T("폴더 접근", "Folder access")
        case "ccd_session_mgmt__set_remote_control": return "Remote Control"
        default: return nil
        }
    }

    // MARK: - 주고받는 내용

    struct Option: Codable, Equatable {
        var label: String
        var detail: String
        /// 고르면 보낼 글 (추천만. 화면에는 label을 보인다)
        var send = ""
    }

    struct Question: Codable, Equatable {
        var question: String
        var header: String
        var options: [Option]
        var multiSelect: Bool
    }

    enum Kind: String, Codable { case question, permission, notice, next }

    struct Request: Codable, Identifiable, Equatable {
        var id: String
        var source: String
        var kind: Kind
        var project: String
        var hostBundle: String
        var hostPID: Int
        var hookPID: Int
        var questions: [Question]
        /// 실행 허락: 무엇을 하려는지 (도구 이름, 명령·파일)
        var tool: String = ""
        var detail: String = ""
        /// 추천: 어느 세션이 끝났는지
        var session: String = ""
        var created = Date()

        var agent: AgentSource { AgentSource(rawValue: source) ?? .claude }
        /// 앱 자체 카드에서 승인을 기다린다는 알림
        var isCard: Bool { kind == .notice && !tool.isEmpty }
        var target: String? { hostBundle.isEmpty ? nil : "\(hostBundle)|\(hostPID)" }
    }

    struct Reply: Codable, Equatable {
        enum Kind: String, Codable { case answer, allow, deny, release }
        var kind: Kind
        /// 질문 → 답 (여러 개를 고르면 ", "로 잇는다)
        var answers: [String: String] = [:]
        /// 거부할 때 에이전트에게 전할 말
        var message: String = ""
    }

    // MARK: - 훅 입력 → 질문

    /// Claude Code·Codex의 훅 입력(JSON)에서 질문을 만든다. 노치에서 다룰 것이 아니면 nil.
    static func request(from input: [String: Any], source: AgentSource) -> Request? {
        let event = input["hook_event_name"] as? String ?? ""
        let tool = input["tool_name"] as? String ?? ""
        let toolInput = input["tool_input"] as? [String: Any] ?? [:]
        let cwd = input["cwd"] as? String ?? FileManager.default.currentDirectoryPath
        var request = Request(id: UUID().uuidString, source: source.rawValue, kind: .question, project: URL(fileURLWithPath: cwd).lastPathComponent,
                              hostBundle: "", hostPID: 0, hookPID: Int(getpid()), questions: [])
        switch (source, event) {
        case (.claude, "PreToolUse") where tool == "AskUserQuestion":
            request.questions = questions(toolInput["questions"])
            guard !request.questions.isEmpty else { return nil }
        case (.claude, "PermissionRequest"), (.codex, "PermissionRequest"):
            // 질문·계획 승인은 따로 다룬다 (여기서 다시 묻지 않음)
            guard !["AskUserQuestion", "ExitPlanMode"].contains(tool) else { return nil }
            request.kind = .permission
            request.tool = tool
            request.detail = permissionDetail(toolInput)
        case (.claude, "Stop"):
            // 추천 내용은 본 앱이 기억하고 있다. 없으면 본 앱이 바로 돌려보낸다.
            request.session = input["session_id"] as? String ?? ""
            guard !request.session.isEmpty else { return nil }
            request.kind = .next
        default:
            return nil
        }
        return request
    }

    /// Antigravity의 PreToolUse 입력(ask_question)에서 알림용 질문을 만든다
    static func antigravityNotice(from input: [String: Any]) -> Request? {
        guard let call = input["toolCall"] as? [String: Any], (call["name"] as? String) == "ask_question" else { return nil }
        var args = call["args"] as? [String: Any]
        if args == nil, let text = call["args"] as? String, let data = text.data(using: .utf8) {
            args = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
        let list = questions(args?["questions"])
        guard !list.isEmpty else { return nil }
        let folder = (input["workspacePaths"] as? [String])?.first ?? FileManager.default.currentDirectoryPath
        return Request(id: UUID().uuidString, source: AgentSource.antigravity.rawValue, kind: .notice,
                       project: URL(fileURLWithPath: folder).lastPathComponent, hostBundle: "", hostPID: 0, hookPID: 0, questions: list)
    }

    /// 질문 목록. Claude: question·header·options[label, description]·multiSelect, Antigravity: question·options(글자 또는 label)·is_multi_select
    static func questions(_ raw: Any?) -> [Question] {
        (raw as? [[String: Any]] ?? []).compactMap { q in
            guard let text = q["question"] as? String, !text.isEmpty else { return nil }
            let options: [Option] = (q["options"] as? [Any] ?? []).compactMap { o in
                if let s = o as? String { return Option(label: s, detail: "") }
                guard let d = o as? [String: Any], let label = d["label"] as? String ?? d["text"] as? String else { return nil }
                return Option(label: label, detail: d["description"] as? String ?? "")
            }
            return Question(question: text, header: q["header"] as? String ?? "", options: options,
                            multiSelect: q["multiSelect"] as? Bool ?? q["is_multi_select"] as? Bool ?? false)
        }
    }

    /// 실행 허락에 보일 내용: 명령, 파일, 주소, 설명 순
    static func permissionDetail(_ input: [String: Any]) -> String {
        if let command = input["command"] as? String { return command }
        if let parts = input["command"] as? [String] { return parts.joined(separator: " ") }
        for key in ["file_path", "path", "url", "pattern", "description", "prompt"] {
            if let value = input[key] as? String, !value.isEmpty { return value }
        }
        return ""
    }

    // MARK: - 답 → 훅 출력

    /// 에이전트에게 돌려줄 표준 출력. nil이면 아무것도 쓰지 않는다 (원래 화면에서 묻기).
    static func output(for reply: Reply, request: Request, input: [String: Any]) -> String? {
        let body: [String: Any]
        switch (request.kind, reply.kind) {
        case (.next, .answer):
            return reply.message.isEmpty ? nil : nextMessage(reply.message)
        case (.question, .answer):
            var updated = input["tool_input"] as? [String: Any] ?? [:]
            updated["answers"] = reply.answers
            body = ["hookSpecificOutput": ["hookEventName": "PreToolUse", "permissionDecision": "allow", "updatedInput": updated]]
        case (.permission, .allow):
            body = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": ["behavior": "allow"]]]
        case (.permission, .deny):
            var decision: [String: Any] = ["behavior": "deny"]
            if !reply.message.isEmpty { decision["message"] = reply.message }
            body = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
        default:
            return nil
        }
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.withoutEscapingSlashes]) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - 파일 (이 사용자만 읽고 쓰는 폴더)

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Dynamic MacNotch/agent-ask" + channel, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return url
    }

    static func requestFile(_ id: String) -> URL { folder.appendingPathComponent("\(id).request.json") }
    static func replyFile(_ id: String) -> URL { folder.appendingPathComponent("\(id).reply.json") }

    /// 만들 때부터 이 사용자만 읽게 쓴다 (임시 파일에 쓰고 이름을 바꿔, 읽는 쪽이 반쯤 쓴 파일을 보지 않게)
    static func write<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        if rename(temp.path, url.path) != 0 { try? FileManager.default.removeItem(at: temp) }
    }

    /// 질문 id는 훅이 만든 UUID뿐이다 (다른 경로를 가리키지 못하게)
    static func isValidID(_ id: String) -> Bool { UUID(uuidString: id) != nil }

    /// 남은 질문 파일 지우기: 훅이 강제로 끝나면(SIGKILL) 파일이 남는다. 기다리는 시간보다 오래된 것만.
    static func sweep(now: Date = Date()) {
        AgentChannel.sweep(folder, olderThan: waitLimit + 120, now: now)
    }

    static func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // MARK: - 훅 쪽 (에이전트가 실행, 답을 받을 때까지 기다림)

    static func runHook(_ source: AgentSource, arguments: [String]) -> Never {
        let data = (try? FileHandle.standardInput.readToEnd()) ?? Data()
        let input = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let center = DistributedNotificationCenter.default()

        if source == .antigravity {
            // 에이전트의 동작은 바꾸지 않는다 (기본 규칙대로)
            try? FileHandle.standardOutput.write(contentsOf: Data("{\"decision\":\"allow\"}\n".utf8))
            if arguments.contains("--answered") {
                // 질문에 답했다 (PostToolUse): 노치의 알림을 지운다
                center.postNotificationName(goneNote, object: "antigravity", userInfo: nil, deliverImmediately: true)
            } else if var notice = antigravityNotice(from: input) {
                let host = AgentNotify.guiHost()
                notice.hostBundle = host?.bundleIdentifier ?? ""
                notice.hostPID = Int(host?.processIdentifier ?? 0)
                write(notice, to: requestFile(notice.id))
                center.postNotificationName(requestNote, object: notice.id, userInfo: nil, deliverImmediately: true)
            }
            exit(0)
        }

        // 노치 채팅이 띄운 CLI는 추천을 기다리지 않는다
        guard var request = request(from: input, source: source),
              request.kind != .next || ProcessInfo.processInfo.environment["DMN_CHAT"] == nil else { exit(0) }
        let host = AgentNotify.guiHost()
        request.hostBundle = host?.bundleIdentifier ?? ""
        request.hostPID = Int(host?.processIdentifier ?? 0)
        let id = request.id
        write(request, to: requestFile(id))
        func finish(_ text: String?) -> Never {
            try? FileManager.default.removeItem(at: requestFile(id))
            try? FileManager.default.removeItem(at: replyFile(id))
            // 추천: 표준 오류의 글과 종료 코드 2가 쉬던 세션을 깨운다 (asyncRewake)
            if let text, request.kind == .next {
                try? FileHandle.standardError.write(contentsOf: Data((text + "\n").utf8))
                exit(2)
            }
            if let text { try? FileHandle.standardOutput.write(contentsOf: Data((text + "\n").utf8)) }
            exit(0)
        }

        // 본 앱이 받았다고 답하면 그 프로세스 번호도 받는다: 답을 기다리는 동안 앱이 끝나면(종료·다시 시작·충돌) 바로 원래 화면으로
        var acked = false, appPID: pid_t = 0
        let ackObserver = center.addObserver(forName: ackNote, object: id, queue: nil) { note in
            // 다른 앱이 보낸 가짜 응답으로 기다리지 않게, 이 앱의 프로세스가 보낸 것인지 본다
            let pid = pid_t(note.userInfo?["pid"] as? Int ?? 0)
            guard isThisApp(pid) else { return }
            acked = true
            appPID = pid
        }
        _ = ackObserver
        // 에이전트가 훅을 끝내면(사용자가 취소 등) 노치의 질문도 지운다
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler {
                try? FileManager.default.removeItem(at: requestFile(id))   // 본 앱은 파일이 없을 때만 질문을 지운다
                center.postNotificationName(goneNote, object: id, userInfo: nil, deliverImmediately: true)
                finish(nil)
            }
            src.resume()
            signalSources.append(src)
        }
        center.postNotificationName(requestNote, object: id, userInfo: nil, deliverImmediately: true)

        let start = Date()
        while true {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            if let reply = read(Reply.self, from: replyFile(id)) {
                finish(reply.kind == .release ? nil : output(for: reply, request: request, input: input))
            }
            let waited = Date().timeIntervalSince(start)
            // 본 앱이 꺼져 있으면 바로 원래 화면에서 묻는다
            if !acked, waited > ackLimit { finish(nil) }
            // 기다리는 동안 본 앱이 끝났다: 노치의 질문은 사라졌으므로 원래 화면에서 묻는다
            if acked, appPID > 0, kill(appPID, 0) != 0, errno == ESRCH { finish(nil) }
            if waited > waitLimit {
                try? FileManager.default.removeItem(at: requestFile(id))
                center.postNotificationName(goneNote, object: id, userInfo: nil, deliverImmediately: true)
                finish(nil)
            }
        }
    }

    private static var signalSources: [DispatchSourceSignal] = []

    /// 같은 실행 파일로 떠 있는 프로세스인지 (훅과 본 앱은 같은 파일이다)
    static func isThisApp(_ pid: pid_t) -> Bool {
        func path(_ pid: pid_t) -> String? {
            var buffer = [CChar](repeating: 0, count: 4096)
            return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
        }
        guard pid > 0, let theirs = path(pid) else { return false }
        return theirs == path(getpid())
    }

    /// 허락을 묻는 글에 보이지 않는 글자가 숨어 있지 않게: 제어 문자, 방향을 바꾸는 문자, 폭이 없는 문자를 코드로 드러낸다
    static func visible(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            switch s.properties.generalCategory {
            case .control where s != "\n" && s != "\t", .format, .lineSeparator, .paragraphSeparator:
                out.append(contentsOf: String(format: "⟨U+%04X⟩", s.value).unicodeScalars)
            default:
                out.append(s)
            }
        }
        return String(out)
    }
}

// MARK: - 본 앱 쪽

/// 기다리는 질문 목록. 맨 앞 질문을 노치에 상시 표시하고, 길게 누르면 고를 수 있는 팝업을 연다.
final class AgentAskStore: ObservableObject {
    static let shared = AgentAskStore()

    @Published private(set) var requests: [AgentAsk.Request] = []
    /// 긴 명령을 모두 펼쳐 본 질문 (펼치기 전에는 허용할 수 없다)
    @Published private(set) var expandedID: String?
    func expand(_ request: AgentAsk.Request) { expandedID = request.id }
    private weak var center: ActivityCenter?
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    var current: AgentAsk.Request? { requests.first }
    /// 노치에서 한꺼번에 기다릴 수 있는 질문 수. 넘치면 원래 화면에서 묻는다.
    static let maxWaiting = 5

    func start(center: ActivityCenter) {
        self.center = center
        AgentAsk.sweep()
        // 추천 알림이 사라지면 기다리던 훅도 끝낸다 (바뀐 뒤의 값을 본다)
        nextWatch = center.$transient.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.dropFinishedNext() }
        let dnc = DistributedNotificationCenter.default()
        observers.append(dnc.addObserver(forName: AgentAsk.requestNote, object: nil, queue: .main) { [weak self] note in
            guard let id = note.object as? String, AgentAsk.isValidID(id) else { return }
            self?.received(id)
        })
        observers.append(dnc.addObserver(forName: AgentAsk.goneNote, object: nil, queue: .main) { [weak self] note in
            guard let self, let id = note.object as? String else { return }
            // Antigravity가 질문에 답한 뒤에는 그 에이전트의 알림을 지운다
            if id == "antigravity" { return self.remove { $0.kind == .notice && $0.source == id } }
            // 훅은 파일을 먼저 지우고 알린다. 파일이 남아 있으면 다른 앱이 보낸 것으로 보고 질문을 남겨 둔다
            guard AgentAsk.isValidID(id), !FileManager.default.fileExists(atPath: AgentAsk.requestFile(id).path) else { return }
            self.remove { $0.id == id }
        })
        // 질문한 앱으로 돌아가면 거기서 답하도록 넘긴다
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            for r in self.requests where Self.isHost(app, of: r) { self.release(r) }
        })
    }

    private func received(_ id: String) {
        guard let request = AgentAsk.read(AgentAsk.Request.self, from: AgentAsk.requestFile(id)) else { return }
        let settings = AppSettings.shared
        if request.kind == .next { return receivedNext(request) }
        if request.kind == .notice {
            try? FileManager.default.removeItem(at: AgentAsk.requestFile(id))
            guard settings.agentAsk, !isViewing(request) else { return }
            remove { $0.kind == .notice && $0.source == request.source }
            append(request)
            return
        }
        DistributedNotificationCenter.default().postNotificationName(AgentAsk.ackNote, object: id, userInfo: ["pid": Int(getpid())], deliverImmediately: true)
        // 꺼져 있거나, 그 앱을 보고 있거나, 기다리는 질문이 이미 많으면 원래 화면에서 묻는다
        guard settings.agentAsk, !isViewing(request), requests.filter({ $0.kind != .notice }).count < Self.maxWaiting else {
            return reply(request, .init(kind: .release))
        }
        append(request)
    }

    private func append(_ request: AgentAsk.Request) {
        // 질문이 먼저다: 떠 있던 추천은 물러난다
        for r in requests where r.kind == .next { release(r) }
        requests.append(request)
        publish()
        announce(request)
        if timer == nil {
            // 훅이 끝났으면(에이전트에서 취소 등) 지운다. 알리기만 하는 질문은 10분 뒤에 지운다.
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                self?.remove { r in r.kind == .notice || r.hookPID < 0 ? Date().timeIntervalSince(r.created) > AgentAsk.waitLimit : kill(pid_t(r.hookPID), 0) != 0 }
            }
        }
    }

    // MARK: 작업을 마친 뒤의 추천

    /// 세션마다 마지막 추천. 열쇠는 세션
    private var suggestions: [String: (question: AgentAsk.Question, at: Date)] = [:]
    /// 추천을 붙여 완료를 알린 세션 (기존 완료 알림을 또 띄우지 않는다)
    var nextShown: [String: Date] = [:]
    /// 길게 눌러 선택지를 연 추천
    private var openedNext: String?
    private var nextWatch: AnyCancellable?
    /// 질문 팝업이 열려 있는지 (AppDelegate가 정한다)
    var isPageOpen: (() -> Bool)?
    /// 추천이 붙은 완료 알림이 떠 있는 시간: 읽고 길게 누를 수 있게 조금 길게
    static var nextDuration: TimeInterval {
        #if DEV
        if let s = ProcessInfo.processInfo.environment["DMN_NEXT_SECONDS"].flatMap(TimeInterval.init) { return s }
        #endif
        return 10
    }

    func suggest(session: String, _ question: AgentAsk.Question, now: Date = Date()) {
        suggestions = suggestions.filter { now.timeIntervalSince($0.value.at) < AgentAsk.waitLimit }
        suggestions[session] = (question, now)
    }

    /// 새 요청을 보냈다 (앱에서 바로 답한 경우도): 지난 추천은 잊는다
    func prompted(session: String) {
        suggestions[session] = nil
        nextShown[session] = nil
        for r in requests where r.kind == .next && r.session == session { release(r) }
    }

    func expectsNext(_ session: String) -> Bool { suggestions[session] != nil }
    func showedNext(_ session: String) -> Bool { nextShown[session].map { Date().timeIntervalSince($0) < 10 } ?? false }

    private func receivedNext(_ request: AgentAsk.Request) {
        DistributedNotificationCenter.default().postNotificationName(AgentAsk.ackNote, object: request.id, userInfo: ["pid": Int(getpid())], deliverImmediately: true)
        let settings = AppSettings.shared
        // 추천이 없거나, 끄거나, 그 앱을 보고 있거나, 다른 질문이 기다리면 추천 없이 (기존 완료 알림만)
        guard let found = suggestions.removeValue(forKey: request.session), Date().timeIntervalSince(found.at) < AgentAsk.waitLimit,
              settings.agentAlerts, settings.agentAsk, !isViewing(request), requests.isEmpty else { return reply(request, .init(kind: .release)) }
        nextShown = nextShown.filter { Date().timeIntervalSince($0.value) < 10 }
        nextShown[request.session] = Date()
        center?.dismissTransient(kind: .agent)   // 기존 완료 알림이 한발 먼저 떴으면 바꾼다
        var r = request
        r.questions = [found.question]
        append(r)
    }

    /// 길게 눌러 여는 순간: 알림 시간이 지나도 팝업이 남게 한다
    func openNext() {
        guard let r = current, r.kind == .next else { return }
        openedNext = r.id
        publish()
    }

    /// 알림이 사라졌거나 고르지 않고 팝업을 닫은 추천을 끝낸다
    func dropFinishedNext() {
        guard let center, let r = requests.first(where: { $0.kind == .next }), isPageOpen?() != true else { return }
        if openedNext != r.id, center.transient?.targetID == r.id || center.isPending(.agentAsk) { return }
        release(r)
    }

    // MARK: 앱 자체 승인 카드 (화면 제어 등)

    /// 시작했지만 아직 끝나지 않은 카드 도구. 열쇠는 에이전트|세션
    private var cards: [String: AgentAsk.Request] = [:]
    /// 도구를 시작하고 이만큼 지나도 끝나지 않으면 카드가 떠 있는 것으로 본다 (이미 허락된 앱이면 바로 끝난다)
    static let cardDelay: TimeInterval = 1.2

    /// 에이전트의 도구 시작·끝 소식 (AgentLive)
    func live(source: AgentSource, session: String, phase: AgentLive.Phase, tool: String, project: String, hostBundle: String, hostPID: Int) {
        let key = source.rawValue + "|" + session
        if phase == .toolStart, let subject = AgentAsk.cardSubject(tool) {
            endCard(key)
            let r = AgentAsk.Request(id: UUID().uuidString, source: source.rawValue, kind: .notice, project: project, hostBundle: hostBundle,
                                     hostPID: hostPID, hookPID: 0, questions: [.init(
                                        question: T("\(subject): 앱에서 승인해 주세요", "\(subject): approve in the app"), header: "", options: [], multiSelect: false)], tool: tool)
            cards[key] = r
            showCard(key, id: r.id, after: Self.cardDelay)
        } else if let shown = cards[key] {
            // 카드에 답했거나(도구 끝) 다음 일로 넘어갔다. 카드가 뜨기 전의 다른 도구 시작은 함께 실행한 것이라 두고 본다.
            let other = phase == .toolStart || (phase == .toolEnd && tool.isEmpty)
            if !other || requests.contains(where: { $0.id == shown.id }) && phase == .toolStart { endCard(key) }
        }
    }

    private func showCard(_ key: String, id: String, after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, let r = self.cards[key], r.id == id, !self.requests.contains(where: { $0.id == id }) else { return }
            // 노치에서 도구 실행 허락을 먼저 기다리는 중이면, 답한 뒤에 다시 본다 (reply)
            guard !self.requests.contains(where: { $0.kind == .permission && $0.tool == r.tool }) else { return }
            guard AppSettings.shared.agentAsk, !self.isViewing(r) else { return }
            var notice = r
            notice.created = Date()
            self.append(notice)
        }
    }

    private func endCard(_ key: String) {
        guard let r = cards.removeValue(forKey: key) else { return }
        remove { $0.id == r.id }
    }

    /// 카드 도구의 실행 허락에 답했다: 허락했으면 이어서 뜨는 카드를 알리고, 거부했으면 잊는다
    private func permissionAnswered(_ request: AgentAsk.Request, _ kind: AgentAsk.Reply.Kind) {
        guard request.kind == .permission else { return }
        for (key, card) in cards where card.tool == request.tool {
            if kind == .deny { endCard(key) } else { showCard(key, id: card.id, after: Self.cardDelay) }
        }
    }

    // MARK: 답하기

    func answer(_ request: AgentAsk.Request, answers: [String: String]) {
        if request.kind == .next {
            nextShown[request.session] = nil   // 이어서 한 일이 금방 끝나도 그 완료 알림은 뜨게
            let option = request.questions.first?.options.first { answers.values.contains($0.label) }
            return reply(request, .init(kind: .answer, message: option?.send ?? ""))
        }
        reply(request, .init(kind: .answer, answers: answers))
    }
    func allow(_ request: AgentAsk.Request) { reply(request, .init(kind: .allow)) }
    func deny(_ request: AgentAsk.Request, message: String) { reply(request, .init(kind: .deny, message: message)) }

    /// 원래 화면(터미널 등)에서 묻게 한다
    func release(_ request: AgentAsk.Request) {
        if request.kind == .notice { remove { $0.id == request.id } } else { reply(request, .init(kind: .release)) }
    }

    /// 앱이 끝나기 전: 기다리는 질문을 모두 원래 화면(터미널 등)으로 돌려보낸다
    func releaseAll() {
        for r in requests where r.kind != .notice { reply(r, .init(kind: .release)) }
    }

    /// 알림을 그냥 눌렀을 때: 질문한 앱을 열고 거기서 답하게 한다
    func openHost() {
        guard let request = current else { return }
        release(request)
        AgentNotify.open(request.target ?? request.agent.appBundleID)
    }

    private func reply(_ request: AgentAsk.Request, _ reply: AgentAsk.Reply) {
        // 미리보기 질문은 기다리는 훅이 없다
        guard request.hookPID >= 0 else { return remove { $0.id == request.id } }
        defer { permissionAnswered(request, reply.kind) }
        AgentAsk.write(reply, to: AgentAsk.replyFile(request.id))
        DistributedNotificationCenter.default().postNotificationName(AgentAsk.replyNote, object: request.id, userInfo: nil, deliverImmediately: true)
        remove { $0.id == request.id }
    }

    private func remove(where match: (AgentAsk.Request) -> Bool) {
        let before = requests.count
        requests.removeAll(where: match)
        guard requests.count != before else { return }
        publish()
        // 답했거나 사라진 질문의 큰 알림이 떠 있으면 닫는다 (남은 질문은 접힌 노치에 그대로)
        if let shown = center?.transient, shown.kind == .agentAsk, !requests.contains(where: { $0.id == shown.targetID }) {
            center?.dismissTransient(kind: .agentAsk)
        }
        if requests.isEmpty {
            timer?.invalidate()
            timer = nil
        }
    }

    // MARK: 노치 표시

    private func publish() {
        guard let center else { return }
        // 추천은 완료 알림과 그 팝업에만 있고, 접힌 노치에 남기지 않는다
        guard let r = current, r.kind != .next || openedNext == r.id else { return center.removePersistent(.agentAsk) }
        let more = requests.count > 1 ? " +\(requests.count - 1)" : ""
        let label = r.kind == .permission ? T("허락", "Allow?") : r.isCard ? T("승인", "Approve") : r.kind == .next ? T("추천", "Next") : T("질문", "Question")
        center.setPersistent(NotchActivity(
            kind: .agentAsk, priority: ActivityPriority.agentAsk, symbol: r.agent.symbol, tint: r.agent.tint,
            value: .text(label + more), title: r.project.isEmpty ? r.agent.name : "\(r.agent.name) · \(r.project)",
            subtitle: Self.summary(r), targetApp: r.target))
    }

    /// 새 질문: 먼저 상세 카드로 크게 알린다. 그동안 조작하지 않으면(커서를 올리면 멈춤) 접혀서 노치 맨 앞에 남는다.
    /// 카드를 누르면 그 앱이 열리고, 길게 누르면 선택지 팝업이 열린다 (접힌 상태와 같음).
    private func announce(_ r: AgentAsk.Request) {
        if r.kind == .next {
            // 작업 완료 알림에 '길게 눌러 옵션 보기'를 붙인 것
            var done = NotchActivity(
                kind: .agentAsk, priority: ActivityPriority.info, presentation: .detail, duration: Self.nextDuration,
                symbol: r.agent.symbol, tint: r.agent.tint, value: .text(T("완료", "Done")),
                title: r.project.isEmpty ? T("\(r.agent.name) 작업 완료", "\(r.agent.name) Finished") : "\(r.agent.name) · \(r.project)",
                subtitle: T("길게 눌러 옵션 보기", "Long-press for options"), targetApp: r.target)
            done.targetID = r.id
            center?.post(done)
            return
        }
        let label = r.kind == .permission ? T("허락", "Allow?") : r.isCard ? T("승인", "Approve") : T("질문", "Question")
        var card = NotchActivity(
            kind: .agentAsk, priority: ActivityPriority.agentAsk, presentation: .detail, duration: Self.cardDuration,
            symbol: r.agent.symbol, tint: r.agent.tint, value: .text(label),
            title: r.project.isEmpty ? r.agent.name : "\(r.agent.name) · \(r.project)",
            subtitle: Self.summary(r), targetApp: r.target)
        card.targetID = r.id
        center?.post(card)
    }

    /// 큰 알림이 떠 있는 시간 (커서를 올리고 있으면 멈춘다)
    static let cardDuration: TimeInterval = 8

    static func summary(_ r: AgentAsk.Request) -> String {
        switch r.kind {
        case .permission: return AgentNotify.oneLine(AgentAsk.visible("\(r.tool) \(r.detail)"), limit: 80)
        default: return AgentNotify.oneLine(r.questions.first?.question ?? "", limit: 80)
        }
    }

    // MARK: 보고 있는 앱

    private func isViewing(_ r: AgentAsk.Request) -> Bool {
        AgentNotify.viewedApp().map { Self.isHost($0, of: r) } ?? false
    }

    private static func isHost(_ app: NSRunningApplication, of r: AgentAsk.Request) -> Bool {
        if r.hostPID > 0 { return app.processIdentifier == pid_t(r.hostPID) }
        // 질문한 앱을 알 수 없으면 보고 있는 것으로 보지 않는다
        return !r.hostBundle.isEmpty && app.bundleIdentifier == r.hostBundle
    }

    /// 미리보기: 실제 에이전트 없이 질문 하나를 띄운다 (답은 아무 데도 보내지 않음)
    func preview(_ request: AgentAsk.Request) {
        requests.removeAll { $0.hookPID == -1 }
        for r in requests where r.kind == .next { release(r) }
        var r = request
        r.hookPID = -1
        requests.insert(r, at: 0)
        publish()
        announce(r)
    }
}
