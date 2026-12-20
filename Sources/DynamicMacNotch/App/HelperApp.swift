import AppKit
import SwiftUI
import ApplicationServices
import Combine

/// 설정·권한 창 전용 도우미 프로세스.
/// 본 앱이 `--helper=settings|permissions|onboarding`으로 같은 실행 파일을 띄우고,
/// 창이 모두 닫히면 프로세스가 끝나 그 메모리(SwiftUI 폼, 시스템 글꼴·아이콘 캐시 약 20MB)가 통째로 반환된다.
/// 설정 변경은 AppSettings가, 미리보기·재시작은 명령 채널로 본 앱에 전달한다.
enum Helper {
    static let commandNotification = Notification.Name("com.dynamicmacnotch.app.command")
    static let helperNotification = Notification.Name("com.dynamicmacnotch.app.helper")

    /// 본 앱에 명령 보내기 (미리보기, 재시작)
    static func sendToMain(_ command: String) {
        DistributedNotificationCenter.default().postNotificationName(commandNotification, object: command,
                                                                     userInfo: nil, deliverImmediately: true)
    }

    static func mode(from arguments: [String]) -> String? {
        arguments.first { $0.hasPrefix("--helper=") }.map { String($0.dropFirst("--helper=".count)) }
    }
}

/// 설정 창의 HUD 상태 표시용 (도우미 프로세스에서는 손쉬운 사용 허용 여부로 판단)
final class HUDStatus: ObservableObject {
    @Published private(set) var active = AXIsProcessTrusted()
    private var timer: Timer?

    init() {
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            let v = AXIsProcessTrusted()
            if self?.active != v { self?.active = v }
        }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit { timer?.invalidate() }
}

final class HelperDelegate: NSObject, NSApplicationDelegate {
    private let mode: String
    private var settingsWindow: NSWindow?
    private var permissionsWindow: NSWindow?
    private let hud = HUDStatus()
    private var hideItem: NSMenuItem?
    private var dockSetting: AnyCancellable?

    init(mode: String) {
        self.mode = mode
    }

    /// 입력 칸의 ⌘C·⌘V 등은 메뉴의 단축키로 전달된다. 도우미는 메뉴 없이 시작하므로 직접 만든다.
    private func installEditMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: T("닫기", "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: T("끝내기", "Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        // Dock에 있을 때만 가릴 수 있다 (Dock에 없으면 다시 꺼낼 곳이 없음)
        hideItem = appMenu.insertItem(withTitle: T("가리기", "Hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h", at: 1)
        hideItem?.isHidden = true
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: T("편집", "Edit"))
        edit.addItem(withTitle: T("실행 취소", "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: T("실행 복귀", "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: T("오려두기", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: T("복사하기", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: T("붙여넣기", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: T("전체 선택", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    #if DEV
    /// 개발용: DMN_PASTE_TEST=<파일>이면 키 입력 칸에 메뉴 단축키 ⌘V를 보내고 들어간 글자 수만 기록한다 (내용은 남기지 않고, 저장하지 않음)
    private func runPasteTest(_ path: String) {
        func find(_ view: NSView) -> NSSecureTextField? {
            if let field = view as? NSSecureTextField { return field }
            for sub in view.subviews { if let f = find(sub) { return f } }
            return nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            guard let window = NSApp.windows.first(where: { $0.contentView != nil && $0.isVisible }), let field = window.contentView.flatMap(find) else {
                try? "no field\n".write(toFile: path, atomically: true, encoding: .utf8)
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(field)
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: window.windowNumber, context: nil, characters: "v", charactersIgnoringModifiers: "v", isARepeat: false, keyCode: 9)
            let handled = event.map { NSApp.mainMenu?.performKeyEquivalent(with: $0) == true } ?? false
            let count = (field.currentEditor()?.string ?? field.stringValue).count
            try? "handled=\(handled) count=\(count)\n".write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    private func runWindowTests(_ window: NSWindow) {
        // 개발용: DMN_APPEARANCE=dark|light로 시스템 설정을 바꾸지 않고 모양을 확인한다
        if let look = ProcessInfo.processInfo.environment["DMN_APPEARANCE"] {
            window.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua)
        }
        // 개발용: DMN_SETTINGS_HEIGHT=<높이>면 창을 키워 화면 밖에 둔다 (페이지 전체를 캡처해 확인)
        if let height = ProcessInfo.processInfo.environment["DMN_SETTINGS_HEIGHT"].flatMap(Double.init) {
            window.setContentSize(CGSize(width: SettingsView.windowSize.width, height: height))
            window.setFrameOrigin(NSPoint(x: -6000, y: 0))
        }
        // 개발용: DMN_SCROLL="x,y,dy"면 열린 뒤 그 자리에서 스크롤 (제목·창 버튼과 겹치는지 시험)
        if let spec = ProcessInfo.processInfo.environment["DMN_SCROLL"]?.split(separator: ",").compactMap({ Double($0) }), spec.count == 3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak window] in
                guard let window else { return }
                let origin = window.frame.origin, h = window.frame.height
                for _ in 0..<40 {
                    guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(spec[2]), wheel2: 0, wheel3: 0) else { continue }
                    let top = NSScreen.screens.first?.frame.maxY ?? 0
                    cg.location = CGPoint(x: origin.x + spec[0], y: top - (origin.y + h) + spec[1])
                    if let e = NSEvent(cgEvent: cg), let view = window.contentView?.hitTest(NSPoint(x: spec[0], y: h - spec[1])) {
                        view.scrollWheel(with: e)
                    }
                }
            }
        }
        // 개발용: DMN_DRAG="x,y1,y2[,hold]"(창 왼쪽 위 기준 pt, hold면 놓지 않음)면 열린 뒤 그 자리를 눌러 끄는 마우스 이벤트를 보낸다 (순서 끌기 시험)
        if let spec = ProcessInfo.processInfo.environment["DMN_DRAG"]?.split(separator: ",").compactMap({ Double($0) }), spec.count >= 3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak window] in
                guard let window else { return }
                let h = window.contentView?.bounds.height ?? 620
                func send(_ type: NSEvent.EventType, _ y: Double) {
                    if let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: spec[0], y: h - y), modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                  context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { window.sendEvent(e) }
                }
                send(.leftMouseDown, spec[1])
                for i in 1...10 { send(.leftMouseDragged, spec[1] + (spec[2] - spec[1]) * Double(i) / 10) }
                if spec.count == 3 { send(.leftMouseUp, spec[2]) }
            }
        }
    }
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()
        open(mode)
        // 설정 창에서 켜고 끄면 바로 반영한다
        dockSetting = AppSettings.shared.$settingsInDock.dropFirst().removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self, self.updateDockIcon(), let window = self.settingsWindow else { return }
            self.bringToFront(window)   // 표시 방식이 바뀌면 macOS가 앱을 뒤로 보낼 수 있다
        }
        #if DEV
        if let path = ProcessInfo.processInfo.environment["DMN_PASTE_TEST"] { runPasteTest(path) }
        #endif
        // 본 앱이 다시 '설정 열기'를 요청하면 새 프로세스를 띄우지 않고 이 창을 앞으로 가져온다.
        DistributedNotificationCenter.default().addObserver(forName: Helper.helperNotification, object: nil,
                                                            queue: .main) { [weak self] n in
            guard let self, let command = n.object as? String else { return }
            if command == "close" {
                NSApp.terminate(nil)
                return
            }
            #if DEV
            if command == "redbutton" { (self.settingsWindow ?? self.permissionsWindow)?.performClose(nil); return }   // 개발용: 빨간 버튼으로 닫기
            if command == "dock" { AppSettings.shared.settingsInDock.toggle(); return }   // 개발용: Dock 표시 켜고 끄기
            if command == "esc" { self.settingsWindow?.cancelOperation(nil); return }
            #endif
            self.open(command)
        }
        // 본 앱이 끝나면 도우미도 끝낸다.
        let parent = getppid()
        let source = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        parentWatch = source
    }

    private var parentWatch: DispatchSourceProcess?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func open(_ mode: String) {
        switch mode {
        case "permissions": showPermissions(onboarding: false)
        case "onboarding": showPermissions(onboarding: true)
        default: showSettings()
        }
    }

    private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(hud: hud)
            let window = makeWindow(title: T("Dynamic MacNotch 설정", "Dynamic MacNotch Settings"), content: view)
            // 유리 창: 제목 막대를 숨기고 내용이 창 전체를 채워, 뒤 화면이 비치게 한다.
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isOpaque = false
            window.backgroundColor = .clear
            window.isMovableByWindowBackground = true
            // 빈 도구 막대를 두면 제목 막대가 높아져 창 버튼이 사이드바 위쪽 안으로 내려온다
            let toolbar = NSToolbar(identifier: "settings")
            window.toolbar = toolbar
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .none
            // SwiftUI가 창 크기를 바꾸지 않게 하고, 정한 크기로 고정
            (window.contentViewController as? NSHostingController<SettingsView>)?.sizingOptions = []
            window.setContentSize(SettingsView.windowSize)
            center(window)
            settingsWindow = window
            #if DEV
            runWindowTests(window)
            #endif
        }
        updateDockIcon()
        present(settingsWindow)
    }

    /// 설정 창이 열려 있고 '설정 열면 Dock에 표시'가 켜져 있을 때만 Dock에 나타난다. 바뀌었으면 true
    @discardableResult
    private func updateDockIcon() -> Bool {
        let inDock = settingsWindow != nil && AppSettings.shared.settingsInDock
        hideItem?.isHidden = !inDock
        let policy: NSApplication.ActivationPolicy = inDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return false }
        return NSApp.setActivationPolicy(policy)
    }

    /// Dock 아이콘을 누르면 열려 있는 창을 앞으로
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window = settingsWindow ?? permissionsWindow { present(window) }
        return false
    }

    private func showPermissions(onboarding: Bool) {
        if permissionsWindow == nil {
            let view = PermissionsView(onboarding: onboarding) { [weak self] in self?.permissionsWindow?.close() }
            permissionsWindow = makeWindow(title: onboarding ? T("Dynamic MacNotch 시작하기", "Welcome to Dynamic MacNotch") : T("권한 관리", "Permissions"), content: view)
        }
        present(permissionsWindow)
    }

    private func makeWindow<V: View>(title: String, content: V) -> NSWindow {
        let host = NSHostingController(rootView: content)
        // HIG: 설정 창은 최소화·확대 버튼을 흐리게 (.miniaturizable·.resizable 없음). 비활성 패널 방식은 만들 때 정해야 한다.
        let window = HelperPanel(contentRect: NSRect(origin: .zero, size: host.view.fittingSize),
                                 styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentViewController = host
        window.title = title
        window.isReleasedWhenClosed = false
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                               queue: .main) { [weak self, weak window] _ in
            if self?.settingsWindow === window { self?.settingsWindow = nil }
            if self?.permissionsWindow === window { self?.permissionsWindow = nil }
            self?.updateDockIcon()
            // 패널은 '마지막 창'으로 세지 않을 수 있어 직접 끝낸다
            if let self, self.settingsWindow == nil, self.permissionsWindow == nil { DispatchQueue.main.async { NSApp.terminate(nil) } }
        }
        center(window)
        return window
    }

    /// 마우스가 있는 화면 가운데에 띄운다.
    private func center(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let v = screen.visibleFrame, size = window.frame.size
            window.setFrameOrigin(NSPoint(x: v.midX - size.width / 2, y: v.midY - size.height / 2))
        }
    }

    private func present(_ window: NSWindow?) {
        #if DEV
        if ProcessInfo.processInfo.environment["DMN_SETTINGS_HEIGHT"] != nil {
            window?.orderFrontRegardless()
            return
        }
        #endif
        if let window { bringToFront(window) }
        #if DEV
        if let window { PresentLog.start(window) }
        #endif
        // 투명 창의 그림자는 그려진 모양(둥근 모서리)을 따라 다시 계산해야 한다
        DispatchQueue.main.async { window?.invalidateShadow() }
    }

    // MARK: - 맨 앞으로 가져오기

    private var frontTimer: Timer?
    private var frontObserver: NSObjectProtocol?

    /// macOS의 활성화 요청은 거절되거나, 막 앞으로 나오는 다른 앱(⌘H로 숨겼다가 Dock에서 연 앱 등)에 밀릴 수 있다.
    /// 한 번만 요청하면 설정 창이 그 앱 뒤에 비활성으로 남으므로, 맨 앞 앱의 키 창이 될 때까지 잠시 창을 위에 띄워 두고 다시 요청한다.
    /// 그 사이 사용자가 다른 곳을 누르면 바로 그만둔다.
    private func bringToFront(_ window: NSWindow) {
        stopBringingToFront(window)
        let start = ProcessInfo.processInfo.systemUptime
        var settled = 0
        window.level = .floating
        requestFront(window)
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self, weak window] timer in
            guard let self, let window, window.isVisible else { timer.invalidate(); return }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            // 시스템은 이 앱을 맨 앞으로 보는데 앱은 활성화 신호를 못 받는 일이 있다 (isActive만 false). 키 창이면 쓸 수 있으므로 앞에 온 것으로 본다.
            let front = NSApp.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()
            if front, window.isKeyWindow {
                settled += 1
                if settled >= 5 { self.stopBringingToFront(window) }   // 0.75초 동안 앞에 있으면 끝
                return
            }
            settled = 0
            let sinceClick = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
            if sinceClick < elapsed, !window.frame.contains(NSEvent.mouseLocation) {
                self.stopBringingToFront(window)
            } else if elapsed > 2 {
                // 끝내 활성화되지 않음: 창은 위에 두고(누르면 활성화됨), 활성화되거나 다른 앱으로 옮기면 보통 높이로
                timer.invalidate()
                self.frontTimer = nil
                self.frontObserver = NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self, weak window] _ in
                    if let window { self?.stopBringingToFront(window) }
                }
            } else {
                self.requestFront(window)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        frontTimer = timer
    }

    private func requestFront(_ window: NSWindow) {
        #if DEV
        // 개발용: DMN_NO_ACTIVATE면 활성화가 계속 거절된 것처럼 동작한다
        if ProcessInfo.processInfo.environment["DMN_NO_ACTIVATE"] != nil { window.makeKeyAndOrderFront(nil); window.orderFrontRegardless(); return }
        #endif
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func stopBringingToFront(_ window: NSWindow) {
        frontTimer?.invalidate()
        frontTimer = nil
        if let frontObserver { NSWorkspace.shared.notificationCenter.removeObserver(frontObserver) }
        frontObserver = nil
        window.level = .normal
    }
}

/// 설정·권한 창. 앱이 활성화되지 않아도 스스로 키 창이 되어 바로 눌리고 입력된다.
/// 보통 창은 앱이 활성화 신호를 받아야만 키 창이 되는데, 그 신호가 빠지면 창이 회색으로 남고 클릭이 먹지 않는다.
private final class HelperPanel: NSPanel {
    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backing, defer: flag)
        isFloatingPanel = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// 패널은 Esc로 닫히지만 설정 창은 닫히지 않게 둔다
    override func cancelOperation(_ sender: Any?) {}
}

#if DEV
/// 개발용: 설정 창이 앞에 오는지 60초 동안 기록한다 ($TMPDIR/dmn-present.txt). 앱 이름과 창 크기만 남기고 제목·내용은 남기지 않는다.
enum PresentLog {
    private static var path: String { NSTemporaryDirectory() + "dmn-present.txt" }
    private static var monitors: [Any] = []
    private static var last = ""
    private static var started = Date()

    static func write(_ line: String) {
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let h = FileHandle(forWritingAtPath: path) else { return }
        h.seekToEndOfFile()
        h.write(Data((String(format: "%.2f ", Date().timeIntervalSince(started)) + line + "\n").utf8))
        h.closeFile()
    }

    private static func windows(at point: CGPoint? = nil) -> String {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.filter { w in
            guard let d = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: d) else { return false }
            return point.map(r.contains) ?? (r.width > 200 && r.height > 200)
        }.prefix(5).map { w in
            let r = CGRect(dictionaryRepresentation: w[kCGWindowBounds as String] as! NSDictionary) ?? .zero
            return "\(w[kCGWindowOwnerName as String] ?? "?")#\(w[kCGWindowOwnerPID as String] ?? 0)@\(w[kCGWindowLayer as String] ?? 0):\(Int(r.width))x\(Int(r.height))"
        }.joined(separator: " > ")
    }

    static func start(_ window: NSWindow) {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        started = Date()
        last = ""
        write("=== open \(Date()) pid=\(getpid())")
        let state = { [weak window] in
            "active=\(NSApp.isActive) key=\(window?.isKeyWindow ?? false) level=\(window?.level.rawValue ?? -1) front=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "-") menubar=\(NSWorkspace.shared.menuBarOwningApplication?.localizedName ?? "-")"
        }
        for i in 0...300 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.2) {
                let line = state() + " | " + windows()
                if line != last { last = line; write(line) }
            }
        }
        let point = { () -> CGPoint in
            let m = NSEvent.mouseLocation
            return CGPoint(x: m.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - m.y)
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown], handler: { e in
            write("CLICK-IN window=\(e.windowNumber == window.windowNumber) \(state()) | \(windows(at: point()))")
            return e
        }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown], handler: { _ in
            write("CLICK-OUT \(state()) | \(windows(at: point()))")
        }) { monitors.append(m) }
    }
}
#endif
