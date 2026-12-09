import AppKit
import SwiftUI
import Combine

/// 디스플레이별 노치(DisplayNotch)를 묶는다. 앱의 나머지 부분은 패널을 직접 만지지 않고 이곳을 거친다.
final class NotchHub {
    let center: ActivityCenter
    let shared: SharedNotchState
    /// 노치를 켠 디스플레이 전부 (주 디스플레이가 먼저). 비는 일이 없다.
    private(set) var displays: [DisplayNotch] = []
    /// 지금 조작의 대상이 되는 노치: 펼쳐진 것, 없으면 맨 앞
    /// 전체 화면이라 꺼 둔 노치는 피한다 (HUD·알약이 꺼진 화면에 뜨지 않게)
    var current: DisplayNotch {
        let uuid = Fullscreen.current(order: displays.map(\.uuid), expanded: displays.first { $0.vm.isExpanded }?.uuid,
                                      hidden: hiddenUUIDs)
        return displays.first { $0.uuid == uuid } ?? displays[0]
    }

    /// 어느 디스플레이에서든 확장이 접힐 때
    let collapsed = PassthroughSubject<Void, Never>()
    /// 어느 디스플레이에서든 호버하거나 확장할 때
    let interacted = PassthroughSubject<Void, Never>()

    var anyExpanded: Bool { displays.contains { $0.vm.isExpanded } }
    var anyHovering: Bool { displays.contains { $0.vm.isHovering } }
    var anyFileDragging: Bool { displays.contains { $0.vm.isFileDragging } }

    private let settings = AppSettings.shared
    private let rootView: (DisplayNotchState) -> NotchRootView
    private let menuProvider: () -> NSMenu
    private let clickHandler: (DisplayNotchState, NotchActivity?, Bool) -> Void
    private var cancellables = Set<AnyCancellable>()
    private var observers: [String: Set<AnyCancellable>] = [:]
    private var syncWork: DispatchWorkItem?

    private var isLocked: () -> Bool = { false }
    private var missionControlActive = false
    private var panelsHidden = false
    private var lockPanelShown = false

    init(center: ActivityCenter, shared: SharedNotchState,
         rootView: @escaping (DisplayNotchState) -> NotchRootView,
         menuProvider: @escaping () -> NSMenu,
         clickHandler: @escaping (DisplayNotchState, NotchActivity?, Bool) -> Void) {
        self.center = center
        self.shared = shared
        self.rootView = rootView
        self.menuProvider = menuProvider
        self.clickHandler = clickHandler
        sync()
        // 화면 구성 변화는 한 번에 여러 번 오므로 모아서 처리한다. 설정 변화는 바로.
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        settings.$notchDisplays.map { _ in () }
            .merge(with: settings.$displayContent.map { _ in () })
            .dropFirst(2)
            .sink { [weak self] in DispatchQueue.main.async { self?.sync() } }
            .store(in: &cancellables)
        settings.$fullscreenCompact.combineLatest(settings.$fullscreenHide)
            .sink { [weak self] compact, hide in DispatchQueue.main.async { self?.updateFullscreenWatch(compact || hide) } }
            .store(in: &cancellables)
        // 무엇을 보일지 정하는 설정이 바뀌면 지금 보이는 항목을 다시 맞춘다
        settings.$displayContent.map { _ in () }
            .merge(with: settings.$displayFallbackToMain.map { _ in () }, settings.$alertScope.map { _ in () },
                   settings.$criticalAlertsEnabled.map { _ in () }, settings.$criticalAlertAdded.map { _ in () },
                   settings.$criticalAlertRemoved.map { _ in () })
            .dropFirst(6)
            .sink { [weak self] in DispatchQueue.main.async { self?.resyncPersistentOrder() } }
            .store(in: &cancellables)
        // 전체 화면이라 꺼 둔 노치에 스크린샷 카드가 오고 가면 그 노치를 켰다 끈다
        center.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.applyFullscreenHideIfNeeded() } }
            .store(in: &cancellables)
        // 자원 측정: 보이는 항목·설정이 바뀌거나 화면이 꺼지고 켜지면 다시 계산
        center.objectWillChange.map { _ in () }
            .merge(with: settings.objectWillChange.map { _ in () })
            .sink { [weak self] in self?.scheduleResourceDemand() }
            .store(in: &cancellables)
        let workspace = NSWorkspace.shared.notificationCenter
        for (name, asleep) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.willSleepNotification, true),
                               (NSWorkspace.screensDidWakeNotification, false), (NSWorkspace.didWakeNotification, false)] {
            workspace.publisher(for: name)
                .sink { [weak self] _ in
                    self?.screensAsleep = asleep
                    self?.scheduleResourceDemand()
                    if !asleep { self?.scheduleFullscreenChecks() }
                }
                .store(in: &cancellables)
        }
    }

    // MARK: - 자원 측정 수요

    private var screensAsleep = false
    private var demandOwners = Set<String>()
    private var demandWork: DispatchWorkItem?

    private func scheduleResourceDemand() {
        demandWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.updateResourceDemand() }
        demandWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    /// 디스플레이마다 노치 칸에 실제로 보이는 자원 지표만 측정한다.
    /// 일회성 알림이 잠깐 가린 것은 보이는 것으로 본다 (끊었다 이으면 더 비싸다).
    /// 측정을 요청한 적이 없으면 측정 객체를 만들지 않는다.
    private func updateResourceDemand() {
        let allPaused = panelsHidden || missionControlActive || screensAsleep || center.lockActivity != nil
        let resource = settings.resourceSlots, both = settings.bothSlots
        var current = Set<String>()
        for display in displays {
            current.insert(display.uuid)
            let paused = allPaused || display.fullscreenHidden   // 전체 화면이라 꺼 둔 노치는 측정하지 않는다
            var metrics = Set<MonitorMetric>()
            if !paused, let top = display.vm.topPersistent {
                if top.kind == .resource { metrics = [resource.left, resource.right] }
                if top.kind == .monitor { metrics = [both.left, both.right] }
            }
            // 자원 사용량 확장 화면(팝업·홈 페이지)이 보이면 네 지표 모두
            if !paused, settings.monitorResourceOn, display.vm.showsResourcePage { metrics = Set(MonitorMetric.resourceMetrics) }
            metrics.formIntersection(MonitorMetric.resourceMetrics)
            guard !metrics.isEmpty || demandOwners.contains(display.uuid) else { continue }
            ResourceSampler.shared.setDemand(.compact(display.uuid), metrics)
            if metrics.isEmpty { demandOwners.remove(display.uuid) } else { demandOwners.insert(display.uuid) }
        }
        for gone in demandOwners.subtracting(current) {
            ResourceSampler.shared.setDemand(.compact(gone), [])
            demandOwners.remove(gone)
        }
    }

    // MARK: - 디스플레이 맞추기

    private func scheduleSync() {
        syncWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.sync() }
        syncWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// 켜야 할 디스플레이와 지금 패널을 비교해 차이만 반영한다
    func sync() {
        var wanted = wantedUUIDs()
        // 연결된 화면이 하나도 없을 때(덮개를 닫고 모니터도 없음)는 지금 패널을 그대로 둔다
        if wanted.isEmpty {
            guard displays.isEmpty else { return }
            wanted = [""]
        }
        // 화면 구성이 바뀌면 전체 화면 여부도 다시 본다 (모니터를 빼고 꽂을 때 꼬이지 않게)
        scheduleFullscreenChecks()
        guard wanted != displays.map(\.uuid) else {
            updateContexts()
            return
        }
        let wasLockDisplay = lockDisplay
        for display in displays where !wanted.contains(display.uuid) {
            observers[display.uuid] = nil
            display.vm.collapseNow()
            display.tearDown()
        }
        displays = wanted.map { uuid in displays.first { $0.uuid == uuid } ?? makeDisplay(uuid) }
        updateContexts()
        center.paused = anyHovering
        // 잠금 중에 잠금 노치가 있던 디스플레이가 사라지면 새 주 디스플레이로 옮긴다
        if lockPanelShown, lockDisplay !== wasLockDisplay { lockDisplay?.setLockPanelVisible(true) }
    }

    // MARK: - 전체 화면 (컴팩트로 · 노치 숨기기)

    /// 전체 화면인 디스플레이 (설정 '전체 화면에서 컴팩트로'나 '노치 숨기기'를 켰을 때만 읽는다)
    private var fullscreenUUIDs = Set<String>()
    /// 전체 화면이라 노치를 꺼 둔 디스플레이 (스크린샷 카드가 떠 있는 동안은 빠진다)
    private(set) var hiddenUUIDs = Set<String>()
    private var lastShowingCheck: Set<String> = []
    private var fullscreenObservers: [NSObjectProtocol] = []
    private var fullscreenChecks: [DispatchWorkItem] = []
    /// 꺼 둔 노치가 있는 동안만 도는 확인 (알림을 놓쳐 전체 화면이 끝났는데 꺼진 채 남지 않게)
    private var hiddenRecheck: Timer?

    private func updateFullscreenWatch(_ on: Bool) {
        fullscreenObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        fullscreenObservers = []
        if on {
            // 전체 화면에 들어가고 나오면 공간이 바뀐다. 앱 전환·앱 종료도 함께 본다.
            for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                         NSWorkspace.didTerminateApplicationNotification] {
                fullscreenObservers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    self?.scheduleFullscreenChecks()
                })
            }
        }
        refreshFullscreen()
    }

    /// 전체 화면 전환 움직임(약 0.7초)이 끝난 뒤의 상태를 본다. 바로·0.4·1·2초에 확인하고, 새로 오면 앞의 확인은 버린다.
    private func scheduleFullscreenChecks() {
        guard settings.fullscreenCompact || settings.fullscreenHide else { return }
        fullscreenChecks.forEach { $0.cancel() }
        fullscreenChecks = [0.4, 1.0, 2.0].map { delay in
            let work = DispatchWorkItem { [weak self] in self?.refreshFullscreen() }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    private func refreshFullscreen() {
        let watching = settings.fullscreenCompact || settings.fullscreenHide
        let now = watching ? Fullscreen.current() : []
        if now != fullscreenUUIDs {
            fullscreenUUIDs = now
            updateContexts()
        }
        applyFullscreenHide()
    }

    /// 노치를 끄고 켜는 곳은 여기 하나다. 매번 설정·전체 화면·지금 노치로 처음부터 계산해 맞춘다 (상태가 어긋나도 다음 확인에서 바로잡힌다).
    private func applyFullscreenHide() {
        let targets = Fullscreen.hidden(fullscreen: fullscreenUUIDs, hideOn: settings.fullscreenHide, displays: displays.map(\.uuid))
        let showing = Set(displays.filter { targets.contains($0.uuid) && Fullscreen.showsThroughHide($0.vm.displayed?.kind) }.map(\.uuid))
        lastShowingCheck = showing
        let hidden = targets.subtracting(showing)
        let changed = hidden != hiddenUUIDs
        hiddenUUIDs = hidden
        for display in displays {
            let hide = hidden.contains(display.uuid)
            guard display.fullscreenHidden != hide else { continue }
            display.setFullscreenHidden(hide)
            if !hide { display.refreshHover() }
        }
        if changed {
            center.paused = anyHovering
            scheduleResourceDemand()
        }
        // 전체 화면인 노치가 있는 동안 (카드 때문에 잠깐 켠 동안 포함) 2초마다 다시 본다
        if targets.isEmpty {
            hiddenRecheck?.invalidate()
            hiddenRecheck = nil
        } else if hiddenRecheck == nil {
            let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refreshFullscreen() }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            hiddenRecheck = t
        }
    }

    /// 알림이 바뀔 때: 전체 화면인 노치가 있고 카드가 보이는 노치가 달라졌을 때만 다시 맞춘다 (평소에는 비교 한 번)
    private func applyFullscreenHideIfNeeded() {
        guard settings.fullscreenHide, !fullscreenUUIDs.isEmpty else { return }
        let showing = Set(displays.filter { fullscreenUUIDs.contains($0.uuid) && Fullscreen.showsThroughHide($0.vm.displayed?.kind) }.map(\.uuid))
        guard showing != lastShowingCheck else { return }
        applyFullscreenHide()
    }

    /// 지금 키보드를 받는 화면(활성 화면)의 노치가 전체 화면이라 꺼져 있는지. HUD 키를 macOS에 넘길지 정한다.
    var focusedDisplayHidden: Bool {
        guard !hiddenUUIDs.isEmpty, let screen = NSScreen.main, let uuid = Displays.uuid(of: screen) else { return false }
        return hiddenUUIDs.contains(uuid)
    }

    /// 각 노치에 자기 상황을 알려 주고, 바뀌었으면 보이는 항목을 다시 맞춘다
    private func updateContexts() {
        let enabled = displays.map(\.uuid)
        let main = Displays.screens.first.flatMap(Displays.uuid(of:)) ?? enabled[0]
        for display in displays {
            let context = DisplayContext(uuid: display.uuid, main: main, enabled: enabled,
                                         fullscreen: fullscreenUUIDs.contains(display.uuid))
            guard context != display.vm.context else { continue }
            display.vm.context = context
            display.vm.resyncPersistentOrder()
        }
    }

    private func wantedUUIDs() -> [String] {
        // 선택한 디스플레이가 없으면 Displays.screen이 고른 화면으로 대신한다 (설정 값은 그대로 두어 다시 연결되면 돌아온다)
        let connected = Displays.screens.compactMap(Displays.uuid(of:))
        let selection = settings.notchDisplays
        let wanted = Displays.enabledUUIDs(selection: selection, content: settings.displayContent, connected: connected)
        if selection == "all" || selection == "main" { return wanted }
        if let uuid = Displays.uuid(selection: selection), connected.contains(uuid) { return wanted }
        return Displays.screen(for: selection).flatMap(Displays.uuid(of:)).map { [$0] } ?? wanted
    }

    private func makeDisplay(_ uuid: String) -> DisplayNotch {
        let state = DisplayNotchState(center: center, shared: shared)
        let display = DisplayNotch(uuid: uuid, vm: state, rootView: rootView(state), menuProvider: menuProvider, clickHandler: clickHandler)
        display.isLocked = isLocked
        observe(display)
        // 숨겨야 하는 동안 생긴 노치는 숨긴 채로 시작한다
        if panelsHidden { display.setMainPanelHidden(true, animated: false) }
        if missionControlActive { display.setMissionControlActive(true) }
        if hiddenUUIDs.contains(uuid) { display.setFullscreenHidden(true) }
        return display
    }

    private func observe(_ display: DisplayNotch) {
        var bag = Set<AnyCancellable>()
        // 확장·페이지가 바뀌면 자원 측정 수요를 다시 계산 (모아서 한 번)
        display.vm.objectWillChange
            .sink { [weak self] in self?.scheduleResourceDemand() }
            .store(in: &bag)
        // 호버는 디스플레이별로 모은다: 하나라도 호버 중이면 알림 시간을 멈춘다
        display.onHoverChanged = { [weak self] in
            guard let self else { return }
            self.center.paused = self.anyHovering
        }
        // 확장은 한 번에 하나: 다른 디스플레이에서 열면 먼저 열려 있던 쪽을 접는다
        display.vm.willExpand = { [weak self, weak display] in
            self?.displays.filter { $0 !== display && $0.vm.isExpanded }.forEach { $0.vm.collapse() }
        }
        display.vm.$isExpanded
            .dropFirst()
            .sink { [weak self] expanded in
                if expanded { self?.interacted.send() } else { self?.collapsed.send() }
            }
            .store(in: &bag)
        display.vm.$isHovering
            .filter { $0 }
            .sink { [weak self] _ in self?.interacted.send() }
            .store(in: &bag)
        observers[display.uuid] = bag
    }

    // MARK: - 모든 디스플레이에

    /// now: 꾸밈 없이 바로 (잠금화면)
    func collapseAll(now: Bool = false) { displays.forEach { now ? $0.vm.collapseNow() : $0.vm.collapse() } }

    /// 음악 팝업이 펼쳐져 있으면 음량 줄을 잠깐 꺼낸다 (HUD 대신). 처리했으면 true
    func flashMediaVolume() -> Bool { displays.contains { $0.vm.flashMediaVolume() } }

    func shake() { displays.forEach { $0.vm.shake() } }

    func releaseKeyFocus() { displays.forEach { $0.releaseKeyFocus() } }

    func resyncPersistentOrder() { displays.forEach { $0.vm.resyncPersistentOrder() } }

    func setIsLocked(_ isLocked: @escaping () -> Bool) {
        self.isLocked = isLocked
        displays.forEach { $0.isLocked = isLocked }
    }

    /// Mission Control은 모든 디스플레이에 함께 뜨므로 노치도 함께 숨기고 함께 돌아온다
    func setMissionControlActive(_ active: Bool) {
        missionControlActive = active
        scheduleResourceDemand()
        if active {
            center.hiddenFromScreen = true
            displays.forEach { $0.setMissionControlActive(true) }
            center.paused = false
        } else {
            displays.forEach { $0.setMissionControlActive(false) }
            center.hiddenFromScreen = false
            displays.forEach { $0.refreshHover() }
        }
    }

    func setMainPanelsHidden(_ hidden: Bool, animated: Bool) {
        panelsHidden = hidden
        scheduleResourceDemand()
        displays.forEach { $0.setMainPanelHidden(hidden, animated: animated) }
    }

    // MARK: - 잠금화면 (창은 주 디스플레이에 하나만 쓴다)

    /// 주 디스플레이가 "노치 없음"이거나 선택되지 않았으면 잠금 노치도 없다
    private var lockDisplay: DisplayNotch? {
        guard let main = Displays.screens.first.flatMap(Displays.uuid(of:)) else { return displays.first }
        return displays.first { $0.uuid == main }
    }

    func setLockPanelVisible(_ visible: Bool) {
        lockPanelShown = visible
        lockDisplay?.setLockPanelVisible(visible)
    }

    func prepareLockPanel() { lockDisplay?.prepareLockPanel() }

    var lockPanelReady: Bool { lockDisplay?.lockPanelReady ?? false }

    func forceRefresh() { displays.forEach { $0.forceRefresh() } }
}
