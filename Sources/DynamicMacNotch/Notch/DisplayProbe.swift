import AppKit

#if DEV
/// 개발용: `--display-probe` 모든 조합을 돌려 규칙을 확인한다.
enum DisplayProbe {
    static func runIfRequested() {
        guard CommandLine.arguments.contains("--display-probe") else { return }
        let main = "M", sub = "S"
        func activity(_ kind: ActivityKind, priority: Int = ActivityPriority.info) -> NotchActivity {
            NotchActivity(kind: kind, priority: priority, symbol: "x")
        }
        var checks = 0, failures: [String] = []
        func check(_ ok: Bool, _ what: @autoclosure () -> String) {
            checks += 1
            if !ok { failures.append(what()) }
        }
        let choices = [DisplayChoice.all, DisplayChoice.kind("vpn"), DisplayChoice.notchOnly, DisplayChoice.none, DisplayChoice.followMain]
        let actives: [Set<ActivityKind>] = [[], [.media], [.vpn], [.vpn, .media], [.call, .media], [.recording], [.timer, .vpn]]
        for subChoice in choices {
            for mainChoice in choices where mainChoice != DisplayChoice.followMain {
                for fallback in [true, false] {
                    for scopeAll in [true, false] {
                        for criticalOn in [true, false] {
                            for active in actives {
                                let rules = DisplayRules(content: [main: mainChoice, sub: subChoice], fallbackToMain: fallback, alertScopeAll: scopeAll,
                                                         criticalEnabled: criticalOn, critical: CriticalAlert.defaults)
                                let enabled = [main, sub].filter { (rules.content[$0] ?? "") != DisplayChoice.none }
                                let name = "main=\(mainChoice) sub=\(subChoice) fb=\(fallback) scope=\(scopeAll) crit=\(criticalOn) active=\(active.map(\.rawValue).sorted())"
                                for uuid in enabled {
                                    let ctx = DisplayContext(uuid: uuid, main: main, enabled: enabled)
                                    let kinds = rules.persistentKinds(ctx, active: active)
                                    let criticalKinds = active.intersection([.call, .recording])
                                    check(kinds.isSubset(of: active), "subset \(name)")
                                    let choice = rules.choice(ctx)
                                    if criticalOn { check(criticalKinds.isSubset(of: kinds), "crit persistent \(name)") }
                                    if choice == DisplayChoice.notchOnly {
                                        check(kinds == (criticalOn ? criticalKinds : []), "notchOnly \(name)")
                                    }
                                    if choice == DisplayChoice.kind("vpn") {
                                        if active.contains(.vpn) {
                                            check(kinds.subtracting(criticalOn ? criticalKinds : []) == [.vpn], "kind active \(name)")
                                        } else if !fallback {
                                            check(kinds == (criticalOn ? criticalKinds : []), "kind inactive, fallback off \(name)")
                                        }
                                    }
                                    if uuid == sub, subChoice == DisplayChoice.kind("vpn"), !active.contains(.vpn), fallback {
                                        let mainCtx = DisplayContext(uuid: main, main: main, enabled: enabled)
                                        check(kinds == rules.persistentKinds(mainCtx, active: active), "fallback shows main \(name)")
                                    }
                                    // 알림: 중요 알림은 켠 디스플레이 전부, 나머지는 범위대로
                                    if criticalOn { check(rules.alertReaches(activity(.timer), ctx), "critical alert \(name)") }
                                    let reachesNormal = rules.alertReaches(activity(.bluetooth), ctx)
                                    check(reachesNormal == (scopeAll || !enabled.contains(main) || uuid == main), "normal alert \(name)")
                                }
                            }
                        }
                    }
                }
            }
        }
        // 요청하신 예: 서브를 VPN으로 두었을 때
        let both = [main, sub], subCtx = DisplayContext(uuid: sub, main: main, enabled: both)
        var rules = DisplayRules(content: [sub: DisplayChoice.kind("vpn")], fallbackToMain: true, alertScopeAll: false, criticalEnabled: true, critical: CriticalAlert.defaults)
        check(rules.persistentKinds(subCtx, active: [.media]) == [.media], "VPN off, fallback on shows main content")
        check(rules.persistentKinds(subCtx, active: [.vpn, .media]) == [.vpn], "VPN on shows VPN")
        rules.fallbackToMain = false
        check(rules.persistentKinds(subCtx, active: [.media]).isEmpty, "VPN off, fallback off shows plain notch")
        // 배터리 부족만 중요 알림이고 충전 시작은 아니다
        check(rules.alertReaches(activity(.battery, priority: ActivityPriority.batteryLow), subCtx), "low battery reaches sub")
        check(!rules.alertReaches(activity(.battery), subCtx), "charging does not reach sub")
        // 중요 알림 끔·기본 항목 제외
        rules.critical = CriticalAlert.defaults.subtracting(["timer"])
        check(!rules.alertReaches(activity(.timer), subCtx), "removed critical stays on main")
        rules.critical.insert("hud")
        check(rules.alertReaches(activity(.hud), subCtx), "added critical reaches sub")
        // 주 디스플레이가 "노치 없음": 따르는 쪽은 모든 항목을 보인다
        let followCtx = DisplayContext(uuid: sub, main: main, enabled: [sub])
        rules = DisplayRules(content: [main: DisplayChoice.none], fallbackToMain: true, alertScopeAll: false, criticalEnabled: true, critical: CriticalAlert.defaults)
        check(rules.persistentKinds(followCtx, active: [.media]) == [.media], "follow main when main has no notch")
        check(rules.alertReaches(activity(.bluetooth), followCtx), "alert moves when main has no notch")
        // 선택 규칙
        let conn = [main, sub]
        check(Displays.enabledUUIDs(selection: "all", content: [:], connected: conn) == conn, "all")
        check(Displays.enabledUUIDs(selection: "all", content: [sub: "none"], connected: conn) == [main], "all minus none")
        check(Displays.enabledUUIDs(selection: "all", content: [main: "none", sub: "none"], connected: conn) == [main], "never empty")
        check(Displays.enabledUUIDs(selection: "one:S", content: [:], connected: conn) == [sub], "one")
        // 실시간 모니터링: 디스플레이마다 따로, 둘 다면 통합, 해제하면 원래대로 (저장값은 그대로)
        let separate = [main: DisplayChoice.kind("aiUsage"), sub: DisplayChoice.kind("resource")]
        var mon = DisplayRules(content: separate, fallbackToMain: true, alertScopeAll: false, criticalEnabled: true, critical: CriticalAlert.defaults, monitor: .ai)
        let mainCtx = DisplayContext(uuid: main, main: main, enabled: both)
        check(mon.persistentKinds(mainCtx, active: [.aiUsage, .resource]) == [.aiUsage], "main shows AI")
        check(mon.persistentKinds(subCtx, active: [.aiUsage, .resource]) == [.resource], "sub shows resource")
        check(mon.neededMonitorKinds(aiOn: true, resourceOn: true) == [.aiUsage, .resource], "both posted when chosen per display")
        check(mon.neededMonitorKinds(aiOn: true, resourceOn: false) == [.aiUsage], "resource off: not posted")
        mon.monitor = .both
        check(mon.choice(mainCtx) == DisplayChoice.kind("monitor") && mon.choice(subCtx) == DisplayChoice.kind("monitor"), "both: every display combined")
        check(mon.persistentKinds(subCtx, active: [.monitor]) == [.monitor], "both: sub shows combined")
        check(mon.neededMonitorKinds(aiOn: true, resourceOn: true) == [.monitor], "both: only combined posted")
        check(mon.content == separate, "stored choices untouched")
        mon.monitor = .ai
        check(mon.persistentKinds(subCtx, active: [.aiUsage, .resource]) == [.resource], "both off: back to the stored choice")
        // '모든 상시 표시'는 표시할 항목의 종류만: 보조가 자원을 골라도 메인의 '모두'에 자원이 끼지 않는다
        let allMain = DisplayRules(content: [sub: DisplayChoice.kind("resource")], fallbackToMain: true, alertScopeAll: false, criticalEnabled: true, critical: CriticalAlert.defaults, monitor: .ai)
        check(allMain.persistentKinds(mainCtx, active: [.aiUsage, .resource, .media]) == [.aiUsage, .media], "all excludes the other monitor kind")
        check(allMain.monitorMapped(DisplayChoice.kind("monitor")) == DisplayChoice.kind("aiUsage"), "combined stored, single mode → that kind")
        let off = DisplayRules(content: [:], fallbackToMain: true, alertScopeAll: false, criticalEnabled: true, critical: CriticalAlert.defaults, monitor: nil)
        check(off.neededMonitorKinds(aiOn: true, resourceOn: true).isEmpty, "live display off: nothing posted")
        // 전체 화면 판단: ① 공간 종류(디스플레이별 UUID, 전체 화면 = 4), ② 없으면 화면 폭·아래 끝까지 덮는 창
        do {
            typealias W = Fullscreen.Window
            let a = CGRect(x: 0, y: 0, width: 1512, height: 982), b = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
            let screens = [(uuid: "A", frame: a), (uuid: "B", frame: b)]
            func space(_ id: String, _ type: Int) -> [String: Any] { ["Display Identifier": id, "Current Space": ["type": type]] }
            check(Fullscreen.fromSpaces([space("A", 0), space("B", 0)], connected: ["A", "B"]) == [], "spaces: none full screen")
            check(Fullscreen.fromSpaces([space("A", 4), space("B", 0)], connected: ["A", "B"]) == ["A"], "spaces: only A")
            check(Fullscreen.fromSpaces([space("a", 0), space("b", 4)], connected: ["A", "B"]) == ["B"], "spaces: UUID case ignored")
            check(Fullscreen.fromSpaces([space("Main", 4)], connected: ["A", "B"]) == nil, "spaces: shared Spaces → fall back to windows")
            check(Fullscreen.fromSpaces([], connected: ["A"]) == nil, "spaces: nothing → fall back")
            check(Fullscreen.sharedSpaceIsFullscreen([space("Main", 4)]) == true, "shared Spaces: full screen")
            check(Fullscreen.sharedSpaceIsFullscreen([space("Main", 0)]) == false, "shared Spaces: desktop → no display is full screen")
            check(Fullscreen.sharedSpaceIsFullscreen([space("A", 4), space("B", 0)]) == nil, "separate Spaces: not shared")
            check(Fullscreen.sharedSpaceIsFullscreen([["Display Identifier": "Main"]]) == nil, "shared Spaces: unknown type")
            // 전체 화면에서 노치 숨기기: 켰을 때 전체 화면인 디스플레이만, 나머지는 그대로
            check(Fullscreen.hidden(fullscreen: ["A"], hideOn: true, displays: ["A", "B"]) == ["A"], "hide: only the full-screen display")
            check(Fullscreen.hidden(fullscreen: ["A"], hideOn: false, displays: ["A", "B"]).isEmpty, "hide off: nothing hidden")
            check(Fullscreen.hidden(fullscreen: [], hideOn: true, displays: ["A", "B"]).isEmpty, "hide: back when full screen ends")
            check(Fullscreen.hidden(fullscreen: ["C"], hideOn: true, displays: ["A", "B"]).isEmpty, "hide: display without a notch ignored")
            check(Fullscreen.hidden(fullscreen: ["A", "B"], hideOn: true, displays: ["A", "B"]) == ["A", "B"], "hide: both full screen")
            check(Fullscreen.hidden(fullscreen: ["A", "B"], hideOn: true, displays: ["A", "B"], showing: ["A"]) == ["B"], "hide: a screenshot card keeps that notch on")
            check(Fullscreen.hidden(fullscreen: ["A"], hideOn: true, displays: ["A", "B"], showing: ["B"]) == ["A"], "hide: a card elsewhere changes nothing")
            check(Fullscreen.showsThroughHide(.screenshot) && !Fullscreen.showsThroughHide(.hud) && !Fullscreen.showsThroughHide(nil), "only the screenshot card shows through")
            check(TrayPasteKey.isCommandV(keyCode: 9, flags: .maskCommand), "tray ⌘V")
            check(!TrayPasteKey.isCommandV(keyCode: 9, flags: [.maskCommand, .maskShift]) && !TrayPasteKey.isCommandV(keyCode: 9, flags: [.maskCommand, .maskAlternate]), "⇧⌘V / ⌥⌘V are not paste")
            check(!TrayPasteKey.isCommandV(keyCode: 9, flags: []) && !TrayPasteKey.isCommandV(keyCode: 8, flags: .maskCommand), "plain V / ⌘C are not paste")
            check(Fullscreen.current(order: ["A", "B"], expanded: nil, hidden: ["A"]) == "B", "current skips a hidden notch")
            check(Fullscreen.current(order: ["A", "B"], expanded: nil, hidden: []) == "A", "current: first when none hidden")
            check(Fullscreen.current(order: ["A", "B"], expanded: nil, hidden: ["A", "B"]) == "A", "current: all hidden → first")
            check(Fullscreen.current(order: ["A", "B"], expanded: "B", hidden: []) == "B", "current: the expanded one")
            let fullA = W(layer: 0, owner: "Safari", frame: CGRect(x: 0, y: 38, width: 1512, height: 944))   // 노치 아래 ~ 화면 끝
            let zoomedA = W(layer: 0, owner: "Safari", frame: CGRect(x: 0, y: 38, width: 1512, height: 870))  // Dock 위까지
            let fullB = W(layer: 0, owner: "Keynote", frame: b)
            let small = W(layer: 0, owner: "Notes", frame: CGRect(x: 100, y: 100, width: 600, height: 500))
            func fs(_ w: [W]) -> Set<String> { Fullscreen.displays(windows: w, screens: screens, ownName: "DynamicMacNotch") }
            check(fs([small]).isEmpty, "windows: normal desktop")
            check(fs([fullA]) == ["A"], "windows: full screen below the notch")
            check(fs([zoomedA]).isEmpty, "windows: zoomed window above the Dock")
            check(fs([fullB, small]) == ["B"], "windows: only the external display")
            check(fs([W(layer: 0, owner: "DynamicMacNotch", frame: a)]).isEmpty, "windows: own windows ignored")
        }

        // 접힌 노치의 글자: 두 언어 모두 칸 안에, 읽을 수 있는 크기로
        do {
            let words = ["On", "Off", "None", "Full", "Done", "Sent", "Failed", "No AirDrop", "Stopped", "Working", "Thinking", "Question", "Allow?",
                         "Approve", "Next", "Ringing", "Recording", "Connected", "Disconnected", "JP",
                         "켜짐", "꺼짐", "켬", "끔", "없음", "완충", "완료", "전송 완료", "전송 실패", "사용 불가", "중단됨", "작업 중", "생각 중", "질문", "허락", "승인",
                         "추천", "수신", "녹화 시작", "연결됨", "해제됨"]
            // 개수가 붙는 것은 코딩 에이전트의 상태뿐이다
            let counted = ["Working", "Thinking", "Question", "Allow?", "Approve", "Next", "작업 중", "생각 중", "질문", "허락", "승인", "추천"]
            for text in words + counted.flatMap({ [$0 + " +1", $0 + " +12"] }) + ["100%", "9:59", "59:59", "1:23:45"] {
                switch CompactLabel.layout(text) {
                case .symbol(let name, _):
                    check(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "compact: no symbol \(name)")
                case .line(let s, let size):
                    check(size >= 11 && CompactLabel.measure(s, size) <= CompactLabel.width + 0.5, "compact: \(text) → \(s) \(size)pt")
                case .lines(let a, let b):
                    check(max(CompactLabel.measure(a, CompactLabel.linesSize), CompactLabel.measure(b, CompactLabel.linesSize)) <= CompactLabel.width, "compact: \(text) → \(a) / \(b)")
                }
            }
        }

        print("checks=\(checks) failures=\(failures.count)")
        failures.prefix(10).forEach { print("  FAIL", $0) }
        exit(failures.isEmpty ? 0 : 1)
    }
}
#endif
