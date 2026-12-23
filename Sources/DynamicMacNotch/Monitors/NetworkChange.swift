import Foundation

struct NetworkState: Equatable {
    var wifiOn = false
    var ssid: String?
    var wifiLinked = false
    var vpnName: String?
    var hotspot = false
    /// 인터넷에 나갈 수 있는 경로가 있는지 (Wi-Fi·유선·핫스팟 무엇이든)
    var online = true
}

/// 네트워크 상태가 바뀌었을 때 무엇을 알릴지 정한다 (순수 계산, `--settings-probe`에서 시험).
///
/// 네트워크를 갈아탈 때는 새 Wi-Fi 이름이 먼저 잡히고 몇 초 뒤에야 인터넷이 된다. 그래서 끊긴 동안의 변화는 따로 알리지 않고,
/// 다시 연결됐을 때 끊기기 전과 비교한다.
struct NetworkChange {
    enum Alert: Equatable {
        case wifiPower(Bool)
        case wifiConnected(String?), wifiDisconnected
        case hotspotConnected(String?), hotspotDisconnected
        /// Wi-Fi가 아닌 연결(유선 등)로 인터넷이 돌아옴. '연결된 네트워크 없음'을 보인 뒤에만
        case otherConnected
        case vpn(from: String?, to: String?)
        /// 인터넷이 끊김: 잠시 뒤에도 끊겨 있으면 '연결된 네트워크 없음'을 보인다
        case checkOffline
    }

    private struct Outage {
        /// 끊기기 전 상태
        var before: NetworkState
        /// 끊긴 동안 Wi-Fi 연결이 풀린 적이 있는지 (이름을 읽을 수 없을 때 갈아탄 것을 아는 방법)
        var linkLost: Bool
        /// '연결된 네트워크 없음'을 보였는지
        var shown = false
    }
    private var outage: Outage?

    var isOffline: Bool { outage != nil }
    mutating func offlineShown() { outage?.shown = true }

    mutating func alerts(from old: NetworkState, to new: NetworkState) -> [Alert] {
        if let lost = outage {
            guard new.wifiOn == old.wifiOn else {
                outage = nil
                return [.wifiPower(new.wifiOn)]
            }
            guard new.online else {
                if !new.wifiLinked { outage?.linkLost = true }
                return []
            }
            outage = nil
            return recovered(lost, new)
        }
        guard new != old else { return [] }
        // 사용자가 Wi-Fi를 직접 끈 경우는 'Wi-Fi 꺼짐'으로 알리므로 끊김으로 보지 않는다
        if old.online, !new.online, new.wifiOn == old.wifiOn {
            outage = Outage(before: old, linkLost: !new.wifiLinked)
            return [.checkOffline]
        }
        // 전원 변화에 딸린 연결·해제는 따로 알리지 않는다
        if new.wifiOn != old.wifiOn { return [.wifiPower(new.wifiOn)] }
        return connection(old, new) + vpn(old, new)
    }

    private func recovered(_ lost: Outage, _ new: NetworkState) -> [Alert] {
        var result = connection(lost.before, new)
        if result.isEmpty || result == [.hotspotDisconnected] || result == [.wifiDisconnected] {
            // 이름을 읽지 못하면 끊겼다 붙은 것으로 갈아탔다고 본다
            let unknown = lost.linkLost && new.wifiLinked && new.ssid == nil
            if lost.shown || unknown {
                result = [!new.wifiLinked ? .otherConnected : new.hotspot ? .hotspotConnected(new.ssid) : .wifiConnected(new.ssid)]
            }
        }
        return result + vpn(lost.before, new)
    }

    private func connection(_ old: NetworkState, _ new: NetworkState) -> [Alert] {
        if new.hotspot, !old.hotspot { return [.hotspotConnected(new.ssid)] }
        // 연결된 채 이름만 잠깐 읽히지 않는 것은 새 연결이 아니다
        let joined = new.wifiLinked && (!old.wifiLinked || (new.ssid != nil && new.ssid != old.ssid))
        if old.hotspot, !new.hotspot {
            // 핫스팟에서 다른 Wi-Fi로 옮겼으면 '해제됨'보다 새로 연결된 것을 알린다
            return [joined && new.ssid != nil ? .wifiConnected(new.ssid) : .hotspotDisconnected]
        }
        if joined { return [new.hotspot ? .hotspotConnected(new.ssid) : .wifiConnected(new.ssid)] }
        return old.wifiLinked && !new.wifiLinked ? [.wifiDisconnected] : []
    }

    private func vpn(_ old: NetworkState, _ new: NetworkState) -> [Alert] {
        old.vpnName == new.vpnName ? [] : [.vpn(from: old.vpnName, to: new.vpnName)]
    }
}
