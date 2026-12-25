import SwiftUI

/// 디스플레이: 노치를 보일 디스플레이, 디스플레이별 상시 표시와 알림 범위.
/// 세부 항목은 디스플레이가 2개 이상 연결된 때만 보인다. 연결 상태가 바뀌면 목록이 바로 갱신된다.
struct DisplaysSettingsPage: View {
    @ObservedObject private var settings = AppSettings.shared
    private let listState = State(initialValue: Displays.all())

    private var list: [DisplayInfo] { listState.wrappedValue }

    private var enabled: [String] {
        Displays.enabledUUIDs(selection: settings.notchDisplays, content: settings.displayContent, connected: list.map(\.uuid))
    }

    var body: some View {
        SettingsForm {
            placementSection
            if list.count > 1 {
                contentSection
                alertSection
            }
            fullscreenSection
            captureSection
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            listState.wrappedValue = Displays.all()
        }
    }

    // MARK: 표시할 디스플레이

    /// 예전 값(builtIn·main)과 지금 연결되지 않은 디스플레이는 실제로 쓰이는 디스플레이로 보여 준다
    private var currentSelection: String {
        if settings.notchDisplays == "all" { return "all" }
        let screen = Displays.screen(for: settings.notchDisplays)
        return screen.flatMap(Displays.uuid(of:)).map(Displays.selection(uuid:)) ?? settings.notchDisplays
    }

    private var placementSection: some View {
        SettingsSection(SectionTitle.show, footer: list.count > 1 ? nil : T("디스플레이를 2개 이상 연결하면 고를 수 있습니다.", "Connect two or more displays to choose.")) {
            ListChoice(T("노치를 표시할 디스플레이", "Show the notch on"), selection: Binding(get: { currentSelection }, set: { settings.notchDisplays = $0 }),
                       items: list.map { (Displays.selection(uuid: $0.uuid), $0.label) } + (list.count > 1 ? [("all", T("모든 디스플레이", "All Displays"))] : []),
                       style: .menu)
                .disabled(list.count < 2)
        }
    }

    // MARK: 상시 표시

    private var contentSection: some View {
        SettingsSection(T("디스플레이별 상시 표시", "Live Activity by Display"),
                        footer: T("'노치 없음'인 디스플레이에는 알림도 뜨지 않습니다.", "A display set to No Notch shows no alerts either."), more: T("선택한 항목이 비활성일 때 대신 표시하지 않으면 기본 노치만 뜹니다. '노치 없음'인 디스플레이에는 알림과 상호작용을 포함해 아무것도 뜨지 않습니다. 노치를 표시하지 않는 디스플레이는 고를 수 없습니다.",
                                  "If nothing replaces an inactive item, only the plain notch appears. A display set to No Notch shows nothing at all, including alerts and interactions. Displays that don't show the notch can't be changed.")) {
            ForEach(list) { row($0) }
            Toggle(T("주 디스플레이로 대신 표시", "Fall back to the main display"), detail: T("고른 항목이 비활성이면 주 디스플레이의 상시 표시를 보입니다.", "When the chosen item is inactive, show the main display's Live Activity."),
                   isOn: $settings.displayFallbackToMain)
        }
    }

    /// 상시 표시 항목 목록. 실시간 모니터링이 둘 다면 AI·자원 두 줄 대신 "AI 및 자원 사용량" 한 줄.
    private var liveKeys: [String] {
        let both = settings.displayRules.monitor == .both
        var keys: [String] = []
        for key in settings.persistentOrder {
            let merged = both && (key == "aiUsage" || key == "resource") ? "monitor" : key
            if !keys.contains(merged) { keys.append(merged) }
        }
        return keys
    }

    /// 이 디스플레이가 '노치를 표시할 디스플레이'로 선택되어 있는지
    private func isSelected(_ uuid: String) -> Bool {
        settings.notchDisplays == "all" || Displays.screen(for: settings.notchDisplays).flatMap(Displays.uuid(of:)) == uuid
    }

    private func row(_ display: DisplayInfo) -> some View {
        let uuid = display.uuid
        let isLastNotch = enabled == [uuid]
        return ChoiceMenu(display.name + (display.isMain ? T(" (주 디스플레이)", " (Main)") : ""),
                      selection: Binding(
                        get: { settings.displayRules.monitorMapped(settings.displayContent[uuid] ?? (display.isMain ? DisplayChoice.all : DisplayChoice.followMain)) },
                        set: { value in
                            guard value != DisplayChoice.none || !isLastNotch else { return }
                            settings.displayContent[uuid] = value
                        })) {
            Text(T("모든 상시 표시", "All Live Activities")).tag(DisplayChoice.all)
            Divider()
            ForEach(liveKeys, id: \.self) { key in
                let off = ActivityKind(rawValue: key)?.liveDisabled(in: settings) ?? false
                Text(ActivityKind.liveName(key) + (off ? T(" (설정에서 꺼짐)", " (Off in Settings)") : "")).tag(DisplayChoice.kind(key))
            }
            Divider()
            Text(T("노치만", "Notch Only")).tag(DisplayChoice.notchOnly)
            Text(isLastNotch ? T("노치 없음 (마지막 노치는 끌 수 없음)", "No Notch (the last notch stays on)") : T("노치 없음", "No Notch"))
                .tag(DisplayChoice.none)
                .disabled(isLastNotch)
            if !display.isMain {
                Text(T("주 디스플레이와 같게", "Same as Main Display")).tag(DisplayChoice.followMain)
            }
        }
        .disabled(!isSelected(uuid))
    }

    // MARK: 화면 공유

    private var captureSection: some View {
        SettingsSection(T("화면 공유", "Screen Sharing"),
                        more: T("켜면 화면 공유·녹화·스크린샷에 노치, 음량·밝기 HUD, 잠금화면 플레이어가 나오지 않습니다. 내 화면에는 그대로 보입니다. 설정 창은 숨기지 않습니다. 일부 화면 공유 앱은 이 설정을 따르지 않을 수 있으니 중요한 자리에서는 먼저 확인해 주세요.",
                                "When on, the notch, the volume and brightness HUD and the lock screen player stay out of screen sharing, recordings and screenshots. You still see them on your own screen. The Settings window is not hidden. Some sharing apps may ignore this, so check first when it matters.")) {
            Toggle(T("화면 공유에서 노치 숨기기", "Hide from screen sharing"), detail: T("공유·녹화·스크린샷에 노치 내용이 나오지 않습니다.", "Keeps the notch out of sharing, recordings and screenshots."), isOn: $settings.hideFromCapture)
        }
    }

    // MARK: 알림

    private var fullscreenSection: some View {
        SettingsSection(T("전체 화면", "Full Screen"),
                        footer: T("다른 디스플레이와 데스크탑의 노치는 그대로 동작합니다.", "Notches on other displays and desktops keep working."),
                        more: T("노치 숨기기를 켜면 전체 화면 앱이 떠 있는 디스플레이에서만 노치가 사라지고 마우스·파일 끌기·알림에 반응하지 않습니다. 스크린샷 카드는 떠 있는 동안만 보여 복사·저장·끌어내기를 할 수 있습니다. 그 화면에서 음량·밝기를 바꾸면 macOS 기본 HUD가 뜹니다. 전체 화면을 끝내면 바로 돌아옵니다. 컴팩트로는 전체 화면 디스플레이에서 상세 알림과 HUD(Liquid 포함)를 노치 안 컴팩트로 보입니다. 전화 수신·스크린샷 카드는 버튼이 필요해 그대로 보입니다. 둘 다 켜면 숨기기가 먼저입니다.",
                                "With Hide on, the notch disappears only on a display with a full-screen app and ignores the mouse, file drags and alerts there. A screenshot card still shows while it is up, so you can copy, save or drag it. Changing volume or brightness on that screen shows the macOS HUD. It comes back as soon as full screen ends. Compact shows detailed alerts and the HUD (including Liquid) as compact in the notch on a full-screen display; incoming-call and screenshot cards keep their buttons. If both are on, Hide wins.")) {
            Toggle(T("전체 화면에서 노치 숨기기", "Hide in full screen"), detail: T("전체 화면인 디스플레이만 노치를 끄고, 끝나면 되돌립니다.", "Turns the notch off only on full-screen displays, then back."), isOn: $settings.fullscreenHide)
            Toggle(T("전체 화면에서 컴팩트로", "Compact in full screen"), detail: T("전체 화면 앱이 있는 디스플레이만 알림·HUD를 컴팩트로 보입니다.", "Only displays with a full-screen app show alerts and the HUD as compact."), isOn: $settings.fullscreenCompact)
                .disabled(settings.fullscreenHide)
        }
    }

    private var alertSection: some View {
        SettingsSection(T("디스플레이별 알림", "Alerts by Display"),
                        footer: T("'노치 없음'인 디스플레이에는 뜨지 않습니다.", "Never shown on a display set to No Notch."), more: T("중요한 알림은 일회성 알림 범위와 상시 표시 선택보다 우선합니다. '노치 없음'인 디스플레이에는 뜨지 않습니다.",
                                  "Important alerts take priority over the alert range and Live Activity choice, but never appear on a display set to No Notch.")) {
            Choice(T("일회성 알림 범위", "Show alerts on"), selection: $settings.alertScope, style: .menu)
            Toggle(T("중요한 알림 모두 표시", "Important alerts everywhere"), detail: T("노치를 켠 모든 디스플레이에 보입니다.", "Shown on every display with a notch."), isOn: $settings.criticalAlertsEnabled)
            DisclosureGroup(T("중요한 알림 항목", "Important Alerts")) {
                ForEach(CriticalAlert.all, id: \.self) { id in
                    Toggle(CriticalAlert.label(id), isOn: criticalBinding(id))
                }
                Button(T("기본값으로 되돌리기", "Restore Defaults")) {
                    settings.criticalAlertAdded = []
                    settings.criticalAlertRemoved = []
                }
                .disabled(settings.criticalAlertAdded.isEmpty && settings.criticalAlertRemoved.isEmpty)
            }
            .disabled(!settings.criticalAlertsEnabled)
        }
    }

    /// 기본 목록과의 차이만 저장한다: 나중에 기본 구성이 바뀌어도 직접 바꾼 것만 유지된다
    private func criticalBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { settings.criticalAlerts.contains(id) }, set: { on in
            let isDefault = CriticalAlert.defaults.contains(id)
            settings.criticalAlertAdded = settings.criticalAlertAdded.filter { $0 != id } + (on && !isDefault ? [id] : [])
            settings.criticalAlertRemoved = settings.criticalAlertRemoved.filter { $0 != id } + (!on && isDefault ? [id] : [])
        })
    }
}
