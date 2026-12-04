import AppKit

/// 트레이 화면이 열려 있고 커서가 그 노치 위에 있을 때 ⌘V를 트레이 붙여넣기로 받는다.
///
/// 노치는 키보드를 가져오지 않는다 (펼치기만 해도 키를 가져오면 다른 앱에 치던 글이 노치로 빨려 들어간다).
/// 대신 트레이 화면이 보이는 동안에만 키 탭을 만들어, 커서가 노치 위에 있을 때의 ⌘V 하나만 가로챈다.
/// 다른 키는 보지도 남기지도 않고 그대로 보낸다. 트레이 화면이 닫히면 탭을 없앤다. 손쉬운 사용 권한이 없으면 조용히 쓰지 않는다
/// (그때는 트레이를 한 번 누른 뒤 ⌘V — `TrayKeyNSView`).
final class TrayPasteKey {
    static let shared = TrayPasteKey()

    private struct Page {
        weak var vm: DisplayNotchState?
        weak var store: TrayStore?
    }

    private var pages: [ObjectIdentifier: Page] = [:]
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    /// 트레이 화면이 나타날 때
    func attach(_ vm: DisplayNotchState, store: TrayStore) {
        pages[ObjectIdentifier(vm)] = Page(vm: vm, store: store)
        updateTap()
    }

    /// 트레이 화면이 사라질 때
    func detach(_ vm: DisplayNotchState) {
        pages[ObjectIdentifier(vm)] = nil
        updateTap()
    }

    /// 지금 ⌘V를 받을 트레이: 그 노치가 펼쳐져 트레이 화면이고, 커서가 노치 위에 있음
    private var target: TrayStore? {
        for page in pages.values {
            guard let vm = page.vm, let store = page.store else { continue }
            if vm.isHovering, vm.isExpanded, vm.expandedPage == .home, vm.homeOption == .tray, !vm.missionControlHidden { return store }
        }
        return nil
    }

    private func updateTap() {
        pages = pages.filter { $0.value.vm != nil && $0.value.store != nil }
        if pages.isEmpty { removeTap() } else { installTap() }
    }

    private func installTap() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                return Unmanaged<TrayPasteKey>.fromOpaque(refcon).takeUnretainedValue().handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        tap = port
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        source = src
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func removeTap() {
        guard let port = tap else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(port)
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type == .keyDown, Self.isCommandV(keyCode: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags),
              let store = target else { return Unmanaged.passUnretained(event) }
        guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return nil }   // 누르고 있어도 한 번만
        TrayPaste.run(store, focus: false)
        return nil   // 앞에 있는 앱에는 붙여넣지 않는다
    }

    /// ⌘V만 (⇧·⌥·⌃가 함께 눌리면 다른 단축키로 본다). 키 9 = V 자리.
    static func isCommandV(keyCode: Int64, flags: CGEventFlags) -> Bool {
        keyCode == 9 && flags.contains(.maskCommand)
            && !flags.contains(.maskShift) && !flags.contains(.maskAlternate) && !flags.contains(.maskControl)
    }
}
