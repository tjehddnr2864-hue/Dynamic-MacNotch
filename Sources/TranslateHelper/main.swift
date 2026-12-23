// 번역 도우미 (dmn-translate): 본 앱이 번역 페이지를 쓰는 동안 띄우는 작은 프로세스.
// 본 앱 실행 파일은 SwiftPM이 SDK 14로 표시해 macOS 번역(Translation)이 설치된 언어도 '내려받기 필요'로 보고
// 번역을 시작하지 않는다. 그래서 번역만 지금 SDK로 빌드한 이 도우미가 맡는다.
// 표준 입력으로 한 줄에 하나씩 요청(JSON)을 받고 표준 출력으로 답한다. 입력이 닫히면(본 앱 종료) 끝난다.
// 번역은 Mac 안에서 하며 네트워크로 글을 보내지 않는다. 언어를 내려받지 않는다 (설치 안 됨이면 그대로 알린다).
// Translation helper launched by the app while the Translate page is in use. One JSON request per line on stdin,
// one JSON reply per line on stdout. Exits when stdin closes. Never downloads languages.
import AppKit
import SwiftUI
import Translation

struct Request: Decodable {
    let id: String
    let op: String          // translate | status | languages
    var text: String?
    var source: String?
    var target: String?
}

struct Reply: Encodable {
    let id: String
    var text: String?
    var status: String?     // installed | supported | unsupported
    var error: String?      // needsDownload | unsupported | failed
    var languages: [String]?
}

@MainActor
final class Runner: ObservableObject {
    @Published var config: TranslationSession.Configuration?
    private var queue: [Request] = []
    private var current: Request?

    func handle(_ req: Request) {
        switch req.op {
        case "status":
            Task {
                let s = await LanguageAvailability().status(from: Self.lang(req.source), to: Self.lang(req.target))
                send(Reply(id: req.id, status: Self.name(s)))
            }
        case "languages":
            Task {
                let all = await LanguageAvailability().supportedLanguages.map { $0.minimalIdentifier }
                send(Reply(id: req.id, languages: all))
            }
        case "translate":
            queue.append(req)
            next()
        default:
            send(Reply(id: req.id, error: "failed"))
        }
    }

    private func next() {
        guard current == nil, !queue.isEmpty else { return }
        let req = queue.removeFirst()
        current = req
        Task {
            let source = Self.lang(req.source), target = Self.lang(req.target)
            switch await LanguageAvailability().status(from: source, to: target) {
            case .installed:
                if config?.source == source, config?.target == target {
                    config?.invalidate()
                } else {
                    config = .init(source: source, target: target)
                }
            case .supported:
                finish(Reply(id: req.id, error: "needsDownload"))
            default:
                finish(Reply(id: req.id, error: "unsupported"))
            }
        }
    }

    /// translationTask가 세션을 주면 지금 요청을 번역한다
    func run(_ session: TranslationSession) async {
        guard let req = current else { return }
        do {
            // 줄마다 따로 번역해 줄바꿈을 그대로 둔다 (한 번에 보내면 빈 줄이 더 생긴다)
            let lines = (req.text ?? "").components(separatedBy: "\n")
            let requests = lines.enumerated().compactMap { i, line in
                line.trimmingCharacters(in: .whitespaces).isEmpty ? nil : TranslationSession.Request(sourceText: line, clientIdentifier: "\(i)")
            }
            var out = lines.map { $0.trimmingCharacters(in: .whitespaces).isEmpty ? $0 : "" }
            for response in try await session.translations(from: requests) {
                if let i = response.clientIdentifier.flatMap(Int.init), i < out.count { out[i] = response.targetText }
            }
            finish(Reply(id: req.id, text: out.joined(separator: "\n")))
        } catch {
            finish(Reply(id: req.id, error: "failed"))
        }
    }

    private func finish(_ reply: Reply) {
        send(reply)
        current = nil
        next()
    }

    private func send(_ reply: Reply) {
        guard var data = try? JSONEncoder().encode(reply) else { return }
        data.append(0x0A)
        try? FileHandle.standardOutput.write(contentsOf: data)
    }

    static func lang(_ code: String?) -> Locale.Language {
        switch code ?? "" {
        case "zh": return Locale.Language(identifier: "zh-Hans")
        case "zh-TW": return Locale.Language(identifier: "zh-Hant")
        case let c: return Locale.Language(identifier: c)
        }
    }

    static func name(_ s: LanguageAvailability.Status) -> String {
        switch s {
        case .installed: return "installed"
        case .supported: return "supported"
        default: return "unsupported"
        }
    }
}

/// 보이지 않는 1×1 창의 뷰: translationTask는 창에 붙은 뷰에서만 세션을 준다
struct HostView: View {
    @ObservedObject var runner: Runner
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .translationTask(runner.config) { session in await runner.run(session) }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let runner = MainActor.assumeIsolated { Runner() }
let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered, defer: false)
panel.alphaValue = 0
panel.ignoresMouseEvents = true
panel.hasShadow = false
panel.isReleasedWhenClosed = false
panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
panel.contentView = NSHostingView(rootView: HostView(runner: runner))
panel.orderFrontRegardless()

// 표준 입력: 줄마다 요청. 닫히면 끝낸다.
Thread.detachNewThread {
    while let line = readLine(strippingNewline: true) {
        guard let data = line.data(using: .utf8), let req = try? JSONDecoder().decode(Request.self, from: data) else { continue }
        DispatchQueue.main.async { MainActor.assumeIsolated { runner.handle(req) } }
    }
    exit(0)
}
app.run()
