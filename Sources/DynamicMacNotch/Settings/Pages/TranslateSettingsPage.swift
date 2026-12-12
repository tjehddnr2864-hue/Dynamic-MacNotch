import AppKit
import SwiftUI

/// 설정 → 번역: 표시, 저장 방식(자동 저장·자동 삭제), 언어, 저장된 번역.
struct TranslateSettingsPage: View {
    @ObservedObject var settings: AppSettings

    private let usageState = State(initialValue: (count: 0, bytes: Int64(0)))
    private let confirmClearState = State(initialValue: false)

    var body: some View {
        SettingsForm {
            if TranslateLanguages.isAvailable {
                sections
            } else {
                Section {
                    Text(T("번역은 macOS 15 이상에서 쓸 수 있습니다.", "Translation needs macOS 15 or later."))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .alert(T("저장된 번역을 모두 삭제할까요?", "Delete all saved translations?"), isPresented: confirmClearState.projectedValue) {
            Button(T("모두 삭제", "Delete All"), role: .destructive, action: clearStored)
            Button(T("취소", "Cancel"), role: .cancel) {}
        } message: {
            Text(T("번역 \(usageState.wrappedValue.count)개가 삭제되며 되돌릴 수 없습니다.", "\(usageState.wrappedValue.count) translations will be deleted. This can't be undone."))
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshUsage() }
        .onAppear(perform: refreshUsage)
    }

    @ViewBuilder
    private var sections: some View {
        SettingsSection(SectionTitle.show, footer: T("번역은 이 Mac 안에서 하며 글을 밖으로 보내지 않습니다.", "Translation runs on this Mac; your text isn't sent anywhere."),
                        more: T("macOS의 번역 기능을 써서 API 키나 요금이 없습니다. 번역은 '번역' 버튼(⌘↩)을 눌러야만 하고, 클립보드나 화면을 알아서 읽지 않습니다. 언어 감지도 이 Mac 안에서 합니다.",
                                "It uses macOS's built-in translation, so there's no API key or cost. It translates only when you press Translate (⌘↩) and never reads the clipboard or screen on its own. Language detection also runs on this Mac.")) {
            HomePageToggle(settings: settings, key: "translate", title: T("홈에 번역", "Translate in Home"))
            Choice(T("다시 열 때 보여 줄 화면", "When reopened, show"), selection: $settings.translateReopen)
        }
        SettingsSection(T("저장", "Saving"), footer: T("둘 다 끄면 +새 번역을 누를 때 목록에 저장됩니다.", "With both off, + New Translation saves to the list."),
                        more: T("자동 저장을 켜면 번역할 때마다 목록에 저장하고, 같은 번역을 다시 번역하면 그 항목을 고칩니다. '새 번역 때 삭제'를 켜면 +를 눌렀을 때 지금 번역을 저장하지 않고 버리며, 자동 저장으로 저장된 그 항목도 지웁니다. 다른 지난 번역은 그대로 둡니다.",
                                "Auto-save saves each translation to the list and updates it when you translate it again. Discard on New throws away the current translation when you press +, including the item auto-save made for it. Other past translations stay."),
                        disabled: settings.translateAutoDelete, disabledNote: T("자동 삭제를 끄면 바꿀 수 있습니다.", "Turn off Auto-delete to change this.")) {
            Toggle(T("자동 저장", "Auto-save"), detail: T("번역할 때마다 목록에 저장합니다.", "Saves every translation to the list."), isOn: $settings.translateAutoSave)
            Toggle(T("새 번역 때 삭제", "Discard on New"), detail: T("+를 누르면 지금 번역을 저장하지 않고 버립니다.", "+ throws away the current translation."), isOn: $settings.translateDiscardOnNew)
        }
        SettingsSection(T("자동 삭제", "Auto-delete"), footer: T("노치를 닫은 때부터 잽니다. 저장된 목록은 지우지 않습니다.", "Counted from when the notch closes. Saved items stay."),
                        more: T("자동 삭제 중에는 번역을 저장하지 않고 디스크에도 쓰지 않습니다. 노치를 닫은 뒤 정한 시간이 지나면 화면을 비우며, 그 전에 다시 열면 시간을 다시 잽니다. 이미 저장해 둔 번역은 지우지 않습니다.",
                                "While Auto-delete is on, translations aren't saved or written to disk. The screen is cleared once the set time passes after the notch closes; reopening it restarts the timer. Translations you already saved stay."),
                        disabled: settings.translateAutoSave, disabledNote: T("자동 저장을 끄면 바꿀 수 있습니다.", "Turn off Auto-save to change this.")) {
            Toggle(T("자동 삭제", "Auto-delete"), detail: T("저장하지 않고, 닫은 뒤 화면을 비웁니다.", "Doesn't save; clears the screen after closing."), isOn: $settings.translateAutoDelete)
            Indented(enabled: settings.translateAutoDelete) {
                ValueMenu(title: T("삭제 시간", "Delete After"), selection: $settings.translateDeleteAfter, values: Choices.translateDelete,
                          zero: T("즉시", "Immediately"), label: Format.minutes)
            }
        }
        SettingsSection(T("언어", "Languages"), footer: T("처음 쓰는 언어는 시스템 설정에서 한 번 내려받습니다.", "Download a language once in System Settings before first use."),
                        more: T("번역 언어는 macOS가 관리하며 다른 앱의 번역에도 쓰입니다. 시스템 설정 → 일반 → 언어 및 지역 → 번역 언어에서 내려받거나 지울 수 있습니다. 노치에서 내려받지 않은 언어로 번역하면 '언어 내려받기'가 이곳을 엽니다.",
                                "Translation languages are managed by macOS and shared with other apps. Download or remove them in System Settings → General → Language & Region → Translation Languages. If you translate into a language that isn't downloaded, Download in the notch opens it.")) {
            Button(T("시스템 설정에서 언어 관리…", "Manage in System Settings…"), action: TranslateLanguages.openSystemLanguages)
        }
        SettingsSection(T("저장된 번역", "Saved Translations"), footer: T("번역은 이 Mac에 암호화 없이 저장됩니다.", "Translations are saved unencrypted on this Mac."),
                        more: T("저장된 번역은 노치의 번역 목록에서 하나씩 지울 수도 있습니다. 모두 삭제해도 메모·채팅·설정은 지우지 않습니다. 200개를 넘으면 오래된 것부터 지웁니다.",
                                "You can also delete translations one by one from the list in the notch. Delete All keeps memos, chats and settings. Beyond 200, the oldest are removed.")) {
            LabeledContent(T("저장 용량", "Storage")) {
                HStack(spacing: 8) {
                    let usage = usageState.wrappedValue
                    Text(T("\(usage.count)개 · \(ByteCountFormatter.string(fromByteCount: usage.bytes, countStyle: .file))",
                           "\(usage.count) · \(ByteCountFormatter.string(fromByteCount: usage.bytes, countStyle: .file))"))
                        .foregroundStyle(.secondary)
                    Button(T("모두 삭제…", "Delete All…")) {
                        refreshUsage()
                        confirmClearState.wrappedValue = true
                    }
                    .disabled(usageState.wrappedValue.count == 0)
                }
            }
        }
    }

    private func refreshUsage() {
        DispatchQueue.global(qos: .userInitiated).async {
            let usage = TranslateStore.storedUsage()
            DispatchQueue.main.async { usageState.wrappedValue = usage }
        }
    }

    private func clearStored() {
        DispatchQueue.global(qos: .userInitiated).async {
            TranslateStore.deleteAllStored()
            DispatchQueue.main.async {
                Helper.sendToMain("translationscleared")
                refreshUsage()
            }
        }
    }
}
