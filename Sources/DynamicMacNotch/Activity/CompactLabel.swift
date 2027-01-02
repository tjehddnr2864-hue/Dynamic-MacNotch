import AppKit
import SwiftUI

/// 접힌 노치의 좁은 오른쪽 칸에 넣는 글자. 폭을 재서 글자 전체를 같은 크기로 맞추고, 긴 말은 짧은 말·기호·두 줄로 바꾼다.
enum CompactLabel: Equatable {
    case symbol(String, name: String)
    case line(String, size: CGFloat)
    case lines(String, String)

    /// 글자가 들어갈 폭 (날개 56pt에서 양옆 5pt씩 비운다)
    static let width = NotchActivity.compactWing - 10
    static let wordSize: CGFloat = 13.5
    static let linesSize: CGFloat = 10.5

    /// 노치 칸보다 긴 영어 낱말 → 짧은 말. 큰 카드와 팝업에는 원래 말이 그대로 보인다.
    private static let shortWords = ["Question": "Reply", "Recording": "REC"]
    private static let symbols = ["Connected": "checkmark", "Disconnected": "xmark"]

    static func layout(_ text: String, numberSize: CGFloat = NotchActivity.compactNumberSize) -> CompactLabel {
        // 'Thinking +1'처럼 뒤에 붙은 개수는 낱말과 나눠서 본다
        var word = text, count = ""
        if let r = text.range(of: #" \+\d+$"#, options: .regularExpression) {
            word = String(text[..<r.lowerBound])
            count = String(text[r].dropFirst())
        }
        if count.isEmpty, let symbol = symbols[word] { return .symbol(symbol, name: word) }
        word = shortWords[word] ?? word
        if !count.isEmpty {
            let whole = word + " " + count
            return measure(whole, wordSize) <= width ? .line(whole, size: wordSize) : .lines(word, count)
        }
        if word.contains(where: \.isNumber) { return .line(word, size: fitted(word, numberSize)) }
        // 두 낱말('전송 완료')이 한 줄에 안 들어가면 위아래로
        let parts = word.split(separator: " ", maxSplits: 1).map(String.init)
        if parts.count == 2, measure(word, wordSize) > width { return .lines(parts[0], parts[1]) }
        return .line(word, size: fitted(word, wordSize))
    }

    /// 폭에 맞는 글자 크기. 들어가면 기본 크기 그대로.
    static func fitted(_ text: String, _ size: CGFloat) -> CGFloat {
        // 글자가 작아지면 자간이 넓어져 비례대로 줄지 않으므로 조금씩 줄여 가며 잰다
        var s = size
        while s > 8, measure(text, s) > width { s -= 0.25 }
        return s
    }

    /// 숫자가 한 글자씩 그려지므로(RollingText) 글자 폭을 하나씩 더한다
    static func measure(_ text: String, _ size: CGFloat) -> CGFloat {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        return text.reduce(0) { $0 + (String($1) as NSString).size(withAttributes: [.font: font]).width }
    }
}

struct CompactLabelView: View {
    var label: CompactLabel

    var body: some View {
        switch label {
        case .symbol(let symbol, let name):
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .accessibilityLabel(name)
        case .line(let text, let size):
            Group {
                // 숫자만 굴러간다. 낱말은 한 덩어리로 그려 자간이 고르다.
                if text.contains(where: \.isNumber) { RollingText(text: text) } else { Text(text) }
            }
            .font(.system(size: size, weight: .regular, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
        case .lines(let top, let bottom):
            VStack(spacing: -1) {
                Text(top)
                Text(bottom)
            }
            .font(.system(size: CompactLabel.linesSize, weight: .medium, design: .rounded))
            .lineLimit(1)
            .fixedSize()
        }
    }
}
