import CryptoKit
import Foundation

// 업데이트 서명 도구 (scripts/sign-update.sh가 앱의 UpdateSignature.swift와 함께 컴파일한다)
//   keygen <비밀 열쇠 파일>              새 열쇠를 만들고 공개 열쇠를 출력 (이미 있으면 덮어쓰지 않음)
//   sign   <비밀 열쇠 파일> <버전> <zip>  <zip>.sig를 만든다
//   verify <버전> <zip>                  앱에 든 공개 열쇠로 <zip>.sig를 확인
func fail(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }
func sha256(_ path: String) -> String {
    guard let data = FileManager.default.contents(atPath: path) else { fail("cannot read \(path)") }
    return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
func loadKey(_ path: String) -> Curve25519.Signing.PrivateKey {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8),
          let raw = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { fail("cannot read the signing key") }
    return key
}

let args = Array(CommandLine.arguments.dropFirst())
switch (args.first, args.count) {
case ("keygen", 2):
    let key = Curve25519.Signing.PrivateKey()
    let fd = open(args[1], O_WRONLY | O_CREAT | O_EXCL, 0o600)   // 있던 열쇠를 덮어쓰지 않는다
    guard fd >= 0 else { fail("cannot create \(args[1]) (already exists?)") }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    do { try file.write(contentsOf: Data((key.rawRepresentation.base64EncodedString() + "\n").utf8)) } catch { fail("cannot write the key") }
    print("public key: \(key.publicKey.rawRepresentation.base64EncodedString())")
case ("sign", 4):
    let key = loadKey(args[1]), version = args[2], zip = args[3]
    guard let signature = try? key.signature(for: UpdateSignature.message(version: version, sha256: sha256(zip))) else { fail("signing failed") }
    do { try (signature.base64EncodedString() + "\n").write(toFile: zip + ".sig", atomically: true, encoding: .utf8) } catch { fail("cannot write \(zip).sig") }
    print("signed: \(zip).sig")
case ("verify", 3):
    guard let signature = try? String(contentsOfFile: args[2] + ".sig", encoding: .utf8),
          UpdateSignature.isValid(signature, version: args[1], sha256: sha256(args[2])) else { fail("signature check FAILED") }
    print("signature OK")
default:
    fail("usage: sign-update.sh keygen <key> | sign <key> <version> <zip> | verify <version> <zip>")
}
