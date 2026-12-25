import SwiftUI

/// 일반: 앱 전체에 적용되는 설정 (노치 조작은 노치 조작 페이지, 기능별 설정은 각 기능 페이지)
struct GeneralSettingsPage: View {
    @ObservedObject private var settings = AppSettings.shared

    /// 이 설정 창이 열릴 때의 언어 (바뀌었는지 비교용)
    private static let launchLanguage = AppSettings.shared.language
    private let confirmRestartState = State(initialValue: false)

    var body: some View {
        SettingsForm {
            SettingsSection(T("앱", "App")) {
                Choice(T("언어", "Language"), selection: $settings.language, style: .menu)
                if settings.language != Self.launchLanguage {
                    HStack {
                        footnote(T("다시 시작하면 적용됩니다.", "Applies after restarting the app."))
                        Spacer()
                        Button(T("지금 다시 시작", "Restart Now"), action: restart)
                    }
                }
                Toggle(T("메뉴바 아이콘", "Menu bar icon"), isOn: $settings.showStatusItem)
                Toggle(T("자동 업데이트", "Automatic updates"), detail: T("하루 한 번 새 버전을 확인합니다.", "Checks for a new version once a day."), isOn: $settings.autoUpdate)
                Toggle(T("메모리 자동 최적화", "Automatic memory cleanup"), detail: T("기준을 넘으면 쉬는 동안 조용히 다시 시작합니다.", "Above the limit, the app quietly restarts while idle."), isOn: $settings.memoryGuard)
                Indented(enabled: settings.memoryGuard) {
                    ValueMenu(title: T("최적화 기준", "Cleanup limit"), selection: $settings.memoryLimitMB,
                              values: Choices.memoryLimit, label: Format.megabytes)
                }
            }
            SettingsSection(T("설정 창 모양", "Settings Window"), footer: T("흐림을 낮추면 뒤 화면이 또렷하게, 투명도를 높이면 더 많이 비쳐 보입니다.", "Lower blur shows the screen behind more sharply; higher transparency lets more of it through.")) {
                ValueSlider(title: T("배경 흐림", "Background blur"), value: $settings.settingsBlur, range: 0...1, step: 0.05, format: Format.percent)
                ValueSlider(title: T("투명도", "Transparency"), value: $settings.settingsTransparency, range: 0...0.9, step: 0.05, format: Format.percent)
            }
            SettingsSection(T("Dock", "Dock")) {
                Toggle(T("설정 열면 Dock에 표시", "Show in Dock while open"), detail: T("설정 창을 닫으면 Dock에서 사라집니다.", "Leaves the Dock when you close Settings."), isOn: $settings.settingsInDock)
            }
        }
        // 켤 때의 언어로 되돌린 경우에는 묻지 않는다
        .onChange(of: settings.language) { _, new in confirmRestartState.wrappedValue = new != Self.launchLanguage }
        .alert(T("앱을 다시 시작할까요?", "Restart the app?"), isPresented: confirmRestartState.projectedValue) {
            Button(T("다시 시작", "Restart"), action: restart)
            Button(T("나중에", "Later"), role: .cancel) {}
        } message: {
            Text(T("바꾼 언어는 앱을 다시 시작하면 적용됩니다. 설정 창은 잠깐 닫혔다가 다시 열립니다.", "The new language applies after a restart. The Settings window closes briefly and opens again."))
        }
        #if DEV
        // 개발용: DMN_LANG_TEST=<언어>면 언어를 바꾼 것처럼, 끝에 :restart가 붙으면 3초 뒤 '다시 시작'까지 (저장된 언어를 바꾸므로 되돌릴 것)
        .onAppear {
            guard let test = ProcessInfo.processInfo.environment["DMN_LANG_TEST"]?.split(separator: ":"),
                  let language = test.first.flatMap({ AppLanguage(rawValue: String($0)) }) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { settings.language = language }
            if test.count > 1 { DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: restart) }
        }
        #endif
    }

    /// 본 앱을 다시 시작하고, 켜지면 설정 창을 다시 연다
    private func restart() {
        Helper.requestRestart(reopenSettings: true)
        // 이 설정 창(도우미)은 옛 언어라 닫는다. 확인 창이 붙어 있으면 terminate가 기다리므로 먼저 떼고, 그래도 안 끝나면 바로 끝낸다.
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { exit(0) }
    }
}

/// 노치 조작: 누르기·호버·햅틱, 일회성 알림의 기본 표시 시간 (예전에는 일반 페이지에 있었다)
struct NotchControlsSettingsPage: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsForm {
            SettingsSection(T("누르기와 호버", "Press & Hover"), footer: T("마우스는 압력을 알려 주지 않아 길게 누르기만 동작합니다.", "Mice don't report pressure, so only long-press works with a mouse.")) {
                ValueSlider(title: T("길게 누르기 시간", "Long-press duration"), value: $settings.longPressDuration, range: 0.2...0.8, step: 0.05) {
                    Format.seconds($0, digits: 2)
                }
                Toggle(T("깊게 누르기로 열기", "Open with Force Click"), detail: T("트랙패드를 깊게 누르면 바로 열립니다.", "Press firmly on the trackpad to open right away."), isOn: $settings.forceTouchEnabled)
                Choice(T("햅틱 강도", "Haptic strength"), selection: $settings.hapticStrength)
                Toggle(T("호버하면 커지기", "Grow on hover"), detail: T("커서를 올리면 노치가 살짝 커집니다.", "The notch grows slightly under the cursor."), isOn: $settings.hoverPreview)
                Toggle(T("호버로 열기", "Open on hover"), detail: T("누르지 않아도 커서를 올리면 열립니다.", "Opens when the cursor rests on it, no click needed."), isOn: $settings.hoverToOpen)
            }
            SettingsSection(T("일회성 알림", "Alerts"), footer: T("기능별 페이지에서 표시 시간을 '기본값'으로 둔 알림에 적용됩니다.", "Applies to alerts whose Duration is set to Default on their feature page.")) {
                ValueMenu(title: T("기본 표시 시간", "Default duration"), selection: $settings.transientDuration, values: Choices.duration, label: Format.seconds)
            }
        }
    }
}

/// 정보
struct AboutSettingsPage: View {
    private static let repository = "github.com/tjehddnr2864-hue/Dynamic-MacNotch"

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Dynamic MacNotch").font(.title.bold())
            Text(T("버전 ", "Version ") + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")).foregroundStyle(.secondary)
            footnote(T("Apple Silicon(M1 이상) · macOS 14 Sonoma 이상", "Apple Silicon (M1 or later) · macOS 14 Sonoma or later"))
            Link(Self.repository, destination: URL(string: "https://" + Self.repository)!)
                .font(.caption)
            Text(T("애드혹 서명(공증되지 않음)", "Ad-hoc signed (not notarized)")).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 40)
    }
}
