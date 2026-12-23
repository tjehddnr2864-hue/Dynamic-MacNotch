import CryptoKit
import Foundation

/// 업데이트 파일의 출처 확인 (Ed25519).
/// 공개 열쇠만 앱에 들어 있고 비밀 열쇠는 저장소 밖에 둔다. 버전과 SHA-256을 함께 서명하므로
/// 다른 버전의 서명을 옮겨 붙일 수 없다. scripts/sign-update.sh가 이 파일을 함께 컴파일해 같은 형식으로 서명한다.
enum UpdateSignature {
    /// 믿는 공개 열쇠 (base64). 비어 있으면 어떤 업데이트도 설치하지 않는다.
    static let publicKeys: [String] = ["MblB4mOV8iZbDCodjY1kf8RjUg8IUOUrE5woTWpWplY="]

    static func message(version: String, sha256: String) -> Data {
        Data("DynamicMacNotch-update-v1\n\(version)\n\(sha256)\n".utf8)
    }

    static func isValid(_ signature: String, version: String, sha256: String, keys: [String] = publicKeys) -> Bool {
        guard let raw = Data(base64Encoded: signature.trimmingCharacters(in: .whitespacesAndNewlines)), raw.count == 64 else { return false }
        let signed = message(version: version, sha256: sha256)
        return keys.contains { key in
            guard let data = Data(base64Encoded: key), let k = try? Curve25519.Signing.PublicKey(rawRepresentation: data) else { return false }
            return k.isValidSignature(raw, for: signed)
        }
    }
}
