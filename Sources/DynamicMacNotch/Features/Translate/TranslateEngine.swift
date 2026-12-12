import Foundation

/// 번역 도우미(Contents/Helpers/dmn-translate)와 주고받는다.
/// 본 앱 실행 파일은 SDK 14로 표시되어 macOS 번역이 설치된 언어도 '내려받기 필요'로 보고 번역을 시작하지 않으므로,
/// 번역은 지금 SDK로 빌드한 작은 도우미 프로세스가 맡는다. 번역 페이지를 쓰는 동안만 띄우고, 닫은 뒤 잠시 뒤 끝낸다.
/// 모든 호출은 메인 스레드에서 한다.
final class TranslateEngine {
    static let shared = TranslateEngine()

    struct Reply: Decodable {
        var id: String
        var text: String?
        var status: String?
        var error: String?
        var languages: [String]?
    }

    enum Result: Equatable {
        case text(String)
        case needsDownload, unsupported, failed
    }

    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var pending: [String: CheckedContinuation<Reply?, Never>] = [:]
    private var stopWork: DispatchWorkItem?
    /// 페이지를 닫은 뒤 도우미를 끝내기까지
    private static let idleStop: TimeInterval = 30

    static var helperURL: URL? {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/dmn-translate")
    }

    // MARK: - 요청

    @MainActor
    func translate(_ text: String, from source: String, to target: String) async -> Result {
        guard let reply = await call(["op": "translate", "text": text, "source": source, "target": target], timeout: 30) else { return .failed }
        if let text = reply.text { return .text(text) }
        switch reply.error {
        case "needsDownload": return .needsDownload
        case "unsupported": return .unsupported
        default: return .failed
        }
    }

    @MainActor
    func status(from source: String, to target: String) async -> TranslateLanguages.Status {
        switch await call(["op": "status", "source": source, "target": target], timeout: 10)?.status {
        case "installed": return .installed
        case "supported": return .needsDownload
        default: return .unsupported
        }
    }

    @MainActor
    func languages() async -> [String]? {
        await call(["op": "languages"], timeout: 10)?.languages
    }

    // MARK: - 도우미 프로세스

    /// 번역 페이지가 열리면 미리 띄워 둔다 (첫 번역을 빠르게)
    func warmUp() {
        stopWork?.cancel()
        stopWork = nil
        _ = start()
    }

    /// 페이지를 닫으면 잠시 뒤 끝낸다 (그사이 다시 열면 그대로 쓴다)
    func stopSoon() {
        stopWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.stop() }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.idleStop, execute: work)
    }

    var isRunning: Bool { process?.isRunning ?? false }

    @MainActor
    private func call(_ fields: [String: String], timeout: TimeInterval) async -> Reply? {
        guard start() else { return nil }
        let id = UUID().uuidString
        var body = fields
        body["id"] = id
        guard var line = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        line.append(0x0A)
        return await withCheckedContinuation { (cont: CheckedContinuation<Reply?, Never>) in
            pending[id] = cont
            do { try input?.write(contentsOf: line) } catch { resolve(id, nil); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in self?.resolve(id, nil) }
        }
    }

    private func resolve(_ id: String, _ reply: Reply?) {
        guard let cont = pending.removeValue(forKey: id) else { return }
        cont.resume(returning: reply)
    }

    private func start() -> Bool {
        if let p = process, p.isRunning { return true }
        guard TranslateLanguages.isAvailable, let url = Self.helperURL, FileManager.default.isExecutableFile(atPath: url.path) else { return false }
        let p = Process()
        p.executableURL = url
        let inPipe = Pipe(), outPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = FileHandle.nullDevice
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            DispatchQueue.main.async { self?.received(data) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.ended() }
        }
        do { try p.run() } catch { return false }
        process = p
        input = inPipe.fileHandleForWriting
        buffer = Data()
        return true
    }

    private func received(_ data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let reply = try? JSONDecoder().decode(Reply.self, from: Data(line)) { resolve(reply.id, reply) }
        }
    }

    private func ended() {
        process = nil
        input = nil
        for id in Array(pending.keys) { resolve(id, nil) }
    }

    private func stop() {
        stopWork = nil
        guard let p = process else { return }
        try? input?.close()   // 입력이 닫히면 도우미가 스스로 끝난다
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if p.isRunning { p.terminate() } }
    }
}
