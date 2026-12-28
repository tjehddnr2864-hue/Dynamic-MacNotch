import AppKit

/// 다른 앱과 Mac을 제어하는 권한 (예전 이름 '손쉬운 사용').
///
/// macOS 27.0에서 '기기 제어 및 데이터 접근'으로, 27.3에서 '시스템 및 앱 보호 기능 오버라이드'로 이름이 바뀌었다.
/// 27.3부터는 앱을 골라 일부만 허용할 수도 있어, `AXIsProcessTrusted()`는 앱 하나만 허용해도 참이 될 수 있다.
/// 그래서 전체 허용인지, 그 앱이 허용됐는지를 따로 묻는다. 허용은 언제든 바뀌므로 결과를 저장해 두지 않는다.
enum ControlAccess: Equatable {
    case none, someApps, all

    /// 권한 이름이 바뀐 시기
    enum Era: CaseIterable {
        case accessibility, deviceControl, protectionOverride

        static var current: Era {
            if #available(macOS 27.3, *) { return .protectionOverride }
            if #available(macOS 27.0, *) { return .deviceControl }
            return .accessibility
        }

        /// 시스템 설정에 보이는 이름
        var name: String {
            switch self {
            case .accessibility: return T("손쉬운 사용", "Accessibility")
            case .deviceControl: return T("기기 제어 및 데이터 접근", "Device Control and Data Access")
            case .protectionOverride: return T("시스템 및 앱 보호 기능 오버라이드", "System & App Protection Override")
            }
        }

        /// 허용하는 방법 (스위치 하나로 끝나는 예전 macOS에서는 nil)
        func guide(_ access: ControlAccess) -> String? {
            guard self == .protectionOverride else { return nil }
            switch access {
            case .all: return nil
            case .someApps:
                return T("일부 앱만 허용돼 있습니다. 시스템 설정의 ‘\(name)’에서 Dynamic MacNotch를 누르고 ‘Mac 전체 및 모든 앱 제어’를 켜세요.",
                         "Only some apps are allowed. In System Settings, under “\(name)”, click Dynamic MacNotch and turn on “Control Your Entire Mac and All Apps”.")
            case .none:
                return T("시스템 설정의 ‘\(name)’에서 + 버튼으로 Dynamic MacNotch를 추가하고 ‘Mac 전체 및 모든 앱 제어’를 켜세요.",
                         "In System Settings, under “\(name)”, add Dynamic MacNotch with the + button and turn on “Control Your Entire Mac and All Apps”.")
            }
        }
    }

    static var name: String { Era.current.name }

    static var current: ControlAccess {
        resolve(trusted: AXIsProcessTrusted(), trustedForAll: trusted(for: nil))
    }

    static func resolve(trusted: Bool, trustedForAll: Bool) -> ControlAccess {
        trustedForAll ? .all : trusted ? .someApps : .none
    }

    /// 이 앱의 창을 읽고 누를 수 있는지. 허용되지 않은 앱에는 요청을 보내지 않아 허용을 묻는 창이 불쑥 뜨지 않는다.
    static func allows(_ bundleID: String?) -> Bool {
        AXIsProcessTrusted() && trusted(for: bundleID)
    }

    static func allows(pid: pid_t) -> Bool {
        allows(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier)
    }

    /// 전체 제어를 요청한다. 이미 허용돼 있으면 true
    static func request() -> Bool {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        var options: [String: Any] = [prompt: true]
        if #available(macOS 27.3, *) {
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = [kAXTrustedCheckTargetAllApplications as String]
        }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// 묻는 창 없이 확인만 한다. nil이면 모든 앱
    private static func trusted(for bundleID: String?) -> Bool {
        guard #available(macOS 27.3, *) else { return AXIsProcessTrusted() }
        let target = bundleID ?? (kAXTrustedCheckTargetAllApplications as String)
        return AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionTargetBundleIdentifier as String: [target]] as CFDictionary)
    }
}
