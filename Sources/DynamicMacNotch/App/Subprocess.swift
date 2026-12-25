import Foundation

/// 짧게 도는 프로세스를 실행해 출력을 받는다 (이 앱의 도우미, macOS 명령). 끝날 때까지 기다리므로 백그라운드에서 부른다.
enum Subprocess {
    /// 반환: 끝난 상태와 표준 출력. 실행하지 못하면 nil. limit초를 넘기면 끝낸다.
    static func run(_ executable: URL?, _ arguments: [String], input: Data? = nil, limit: TimeInterval) -> (status: Int32, output: Data)? {
        guard let executable else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe(), stdin = input.map { _ in Pipe() }
        if let stdin { process.standardInput = stdin } else { process.standardInput = FileHandle.nullDevice }
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        if let input, let stdin {
            // 입력 쓰기와 출력 읽기를 따로 해야 큰 자료에서 파이프가 막히지 않는다
            DispatchQueue.global(qos: .userInitiated).async {
                try? stdin.fileHandleForWriting.write(contentsOf: input)
                try? stdin.fileHandleForWriting.close()
            }
        }
        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: watchdog)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        return (process.terminationStatus, data)
    }
}
