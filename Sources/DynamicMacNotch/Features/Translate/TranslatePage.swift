import AppKit
import SwiftUI

/// 홈의 번역 페이지: 위에 입력·번역 언어와 ⇄, 가운데 입력 칸(왼쪽)과 읽기 전용 번역 칸(오른쪽), 아래에 상태와 번역 버튼.
/// 번역은 macOS의 Translation으로 Mac 안에서 하며(번역 도우미), 버튼(⌘↩)을 눌러야만 한다.
struct TranslatePage: View {
    @ObservedObject var store: TranslateStore
    /// 노치가 다 열려 이 페이지가 떠 있는 상태
    var active: Bool

    private let editingState = State(initialValue: false)
    private let copiedState = State(initialValue: String?.none)
    private var editing: Bool {
        get { editingState.wrappedValue }
        nonmutating set { editingState.wrappedValue = newValue }
    }

    var body: some View {
        // 목록을 열면 페이지 전체가 칸 하나만큼 왼쪽으로 밀리고, 오른쪽에서 목록이 들어온다.
        // 밀려난 입력 칸은 노치 안쪽 경계에서 잘려 보이지 않는다.
        GeometryReader { geo in
            let width = geo.size.width
            let boxWidth = (width - 8) / 2
            HStack(alignment: .top, spacing: 8) {
                page.frame(width: width)
                TranslateListView(store: store)
                    .frame(width: boxWidth)
                    .padding(.top, 2)
            }
            .frame(width: width, height: geo.size.height, alignment: .leading)
            .offset(x: store.showList ? -(boxWidth + 8) : 0)
        }
        .clipped()
        .contentShape(Rectangle())
        .onChange(of: store.showList) { _, shown in if shown { stopEditing() } }
        .onAppear { store.pageAppeared() }
        .onChange(of: active) { _, isActive in if !isActive { stopEditing() } }
        .onDisappear {
            stopEditing()
            store.pageDisappeared()
        }
    }

    private var page: some View {
        VStack(spacing: 6) {
            topRow.frame(height: 20)
            HStack(spacing: 8) {
                inputBox
                    .allowsHitTesting(!store.showList)   // 밀려나 안 보이는 동안 눌리지 않게
                outputBox
            }
            bottomRow.frame(height: 20)
        }
        .padding(.top, 2)
    }

    // MARK: - 위: 언어 ⇄ 언어, 새 번역, 목록

    private var topRow: some View {
        HStack(spacing: 4) {
            LanguageMenu(store: store, isSource: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { store.swap() } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(store.canSwap ? 0.8 : 0.25))
                    .frame(width: 24, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!store.canSwap)
            .help(T("입력·번역 언어 바꾸기", "Swap languages"))
            .opacity(store.showList ? 0 : 1)   // 목록을 열면 경계에 걸려 반쯤 보이므로 숨긴다
            HStack(spacing: 2) {
                LanguageMenu(store: store, isSource: false)
                Spacer(minLength: 0)
                iconButton("plus", help: T("새 번역", "New Translation")) {
                    stopEditing()
                    store.startNew()
                }
                iconButton(store.showList ? "sidebar.trailing" : "list.bullet", help: T("번역 목록", "Translation List"), active: store.showList) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { store.toggleList() }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 가운데: 입력·번역 칸

    private var inputBox: some View {
        ZStack(alignment: .topLeading) {
            if active && editing {
                TranslateTextView(text: store.input, editable: true, focus: true,
                                  onChange: { store.setInput($0) }, onSubmit: { translate() })
            } else {
                ScrollView(.vertical) {
                    Text(store.input)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollIndicators(.automatic)
                .contentShape(Rectangle())
                .onTapGesture { if active { editing = true } }
            }
            if store.input.isEmpty {
                Text(T("번역할 글", "Text to translate"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.3))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 5)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 0) {
                if !store.input.isEmpty {
                    iconButton("xmark", help: T("지우기", "Clear")) {
                        store.clearInput()
                        if editing { stopEditing(); editing = true }
                    }
                }
                copyButton(store.input, key: "input")
            }
            .padding(2)
        }
    }

    private var outputBox: some View {
        ZStack(alignment: .topLeading) {
            if active && !store.output.isEmpty {
                TranslateTextView(text: store.output, editable: false, focus: false, onChange: { _ in }, onSubmit: {})
            } else {
                Text(store.output)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if store.output.isEmpty {
                Text(placeholder)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.3))
                    .allowsHitTesting(false)
            }
        }
        .opacity(store.outputStale ? 0.45 : 1)
        .padding(.horizontal, 6)
        .padding(.top, 5)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            copyButton(store.output, key: "output").padding(2)
        }
    }

    private var placeholder: String {
        store.phase == .translating ? T("번역하는 중…", "Translating…") : T("번역", "Translation")
    }

    // MARK: - 아래: 상태와 번역 버튼

    private var bottomRow: some View {
        HStack(spacing: 6) {
            status
            Spacer(minLength: 0)
            actionButton
        }
    }

    @ViewBuilder
    private var status: some View {
        switch store.phase {
        case .failed(let message):
            Text(message).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(1)
        case .needsDownload:
            Text(T("이 언어를 먼저 내려받아야 합니다.", "Download this language first.")).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(1)
        default:
            if let code = store.suggestion {
                Button { store.acceptSuggestion() } label: {
                    Text(T("입력 언어 바꾸기: \(TranslateLanguages.name(code))", "Change input to \(TranslateLanguages.name(code))"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
            } else if store.input.count >= TranslateStore.countFrom {
                Text("\(store.input.count.formatted()) / \(TranslateStore.maxLength.formatted())")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(store.tooLong ? .orange : .white.opacity(0.5))
            } else if let code = store.detected, !store.outputStale {
                Text(T("감지한 언어: \(TranslateLanguages.name(code))", "Detected: \(TranslateLanguages.name(code))"))
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if store.phase == .translating {
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                pill(T("중지", "Stop"), prominent: false) { store.cancel() }
            }
        } else if store.phase == .needsDownload {
            pill(T("언어 내려받기", "Download"), prominent: true, action: TranslateLanguages.openSystemLanguages)
                .help(T("시스템 설정 → 일반 → 언어 및 지역 → 번역 언어", "System Settings → General → Language & Region → Translation Languages"))
        } else {
            pill(T("번역 ⌘↩", "Translate ⌘↩"), prominent: true, action: translate)
                .disabled(!store.canTranslate)
                .opacity(store.canTranslate ? 1 : 0.4)
                .help(store.tooLong ? T("\(TranslateStore.maxLength.formatted())자까지 번역할 수 있습니다", "Up to \(TranslateStore.maxLength.formatted()) characters") : "")
        }
    }

    private func translate() {
        TranslateInputNSTextView.commitComposition()   // 한글 조합 중이면 먼저 확정
        store.translate()
    }

    private func stopEditing() {
        guard editing else { return }
        TranslateInputNSTextView.commitComposition()
        editing = false
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    // MARK: - 부품

    private func copyButton(_ text: String, key: String) -> some View {
        let copied = copiedState.wrappedValue == key
        return iconButton(copied ? "checkmark" : "doc.on.doc", help: T("복사", "Copy")) {
            TranslateStore.copy(text)
            copiedState.wrappedValue = key
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if copiedState.wrappedValue == key { copiedState.wrappedValue = nil }
            }
        }
        .disabled(text.isEmpty)
        .opacity(text.isEmpty ? 0.35 : 1)
    }

    private func iconButton(_ symbol: String, help: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(active ? 1 : 0.7))
                .frame(width: 20, height: 18)
                .background(Color.white.opacity(active ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func pill(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.top, 1.5)   // ⌘↩ 기호 때문에 글자가 위로 떠 보여 살짝 내린다
                .frame(height: 19)
                .background(prominent ? Color.accentColor : Color.white.opacity(0.15), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// 언어 고르기: 맨 위 '언어 감지'(입력 쪽만), 최근 언어, 전체
private struct LanguageMenu: View {
    @ObservedObject var store: TranslateStore
    var isSource: Bool

    var body: some View {
        let current = isSource ? store.source : store.target
        Menu {
            if isSource { item(TranslateLanguages.auto, current: current) }
            let recent = store.recent.filter(TranslateLanguages.supported.contains)
            if !recent.isEmpty {
                Section(T("최근", "Recent")) { ForEach(recent, id: \.self) { item($0, current: current) } }
            }
            Section(T("모든 언어", "All Languages")) {
                ForEach(TranslateLanguages.sortedByName(TranslateLanguages.supported), id: \.self) { item($0, current: current) }
            }
        } label: {
            HStack(spacing: 3) {
                Text(label(current))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.85))
            .contentShape(Rectangle())
        }
        // AppKit 단추로 그리는 .borderlessButton은 노치가 열리며 커지는 동안 매 프레임 다시 그려져 글자 그림이 쌓인다 (열 때마다 약 280KB)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func label(_ code: String) -> String {
        if isSource, code == TranslateLanguages.auto, let found = store.detected {
            return T("감지 · \(TranslateLanguages.name(found))", "Detect · \(TranslateLanguages.name(found))")
        }
        return TranslateLanguages.name(code)
    }

    private func item(_ code: String, current: String) -> some View {
        Button {
            if isSource { store.setSource(code) } else { store.setTarget(code) }
        } label: {
            if code == current { Label(TranslateLanguages.name(code), systemImage: "checkmark") } else { Text(TranslateLanguages.name(code)) }
        }
    }
}

/// 저장된 번역 목록 (번역 칸 자리). 누르면 불러오고, 우클릭으로 삭제.
private struct TranslateListView: View {
    @ObservedObject var store: TranslateStore

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 3) {
                ForEach(store.summaries ?? []) { s in
                    Button { store.open(s.id) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.95))
                            Text("\(s.pair) · \(Self.date(s.updated))")
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(s.id == store.entryID ? 0.16 : 0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(T("삭제", "Delete"), role: .destructive) { store.delete(s.id) }
                    }
                }
                if store.summaries?.isEmpty ?? true {
                    Text(T("저장된 번역이 없습니다", "No saved translations"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.top, 8)
                }
            }
        }
    }

    private static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f.string(from: d)
    }
}

// MARK: - 글 칸 (AppKit)

/// 입력 칸(편집)·번역 칸(선택·복사만). 한글 조합, ⌘C·⌘V·⌘A·⌘Z, ⌘↩ 번역.
private struct TranslateTextView: NSViewRepresentable {
    var text: String
    var editable: Bool
    var focus: Bool
    var onChange: (String) -> Void
    var onSubmit: () -> Void

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TranslateTextView
        init(_ parent: TranslateTextView) { self.parent = parent }

        func textDidChange(_ note: Notification) {
            guard let t = note.object as? NSTextView else { return }
            parent.onChange(t.string)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.scrollerKnobStyle = .light
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsetsZero

        let tv = TranslateInputNSTextView(usingTextLayoutManager: false)
        MemoNSTextView.disableExtras(tv)
        tv.isRichText = false
        tv.isEditable = editable
        tv.isSelectable = true
        tv.allowsUndo = editable
        tv.drawsBackground = false
        tv.textColor = .white
        tv.insertionPointColor = .white
        tv.font = .systemFont(ofSize: 12)
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.typingAttributes = [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 12)]
        tv.string = text
        tv.delegate = context.coordinator
        tv.onSubmit = onSubmit
        tv.isInput = editable
        scroll.documentView = tv
        if focus {
            tv.onWindow = { [weak tv] in
                guard let tv else { return }
                tv.window?.makeKey()
                tv.window?.makeFirstResponder(tv)
                let end = (tv.string as NSString).length
                tv.setSelectedRange(NSRange(location: end, length: 0))
                tv.scrollRangeToVisible(NSRange(location: end, length: 0))
            }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? TranslateInputNSTextView else { return }
        tv.onSubmit = onSubmit
        // 밖에서 바뀌었을 때만 (지우기·불러오기·새 번역·번역 결과). 조합 중에는 건드리지 않는다.
        if tv.string != text, !tv.hasMarkedText() {
            tv.string = text
            if !editable { tv.scrollToBeginningOfDocument(nil) }
            tv.undoManager?.removeAllActions()
        }
    }
}

/// 번역 페이지의 글 칸. 입력 칸은 하나뿐이라 번역 버튼이 조합 중인 글자를 확정할 수 있게 기억해 둔다.
final class TranslateInputNSTextView: MemoNSTextView {
    var onSubmit: (() -> Void)?
    var isInput = false
    private static weak var currentInput: TranslateInputNSTextView?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if isInput, window != nil { Self.currentInput = self }
    }

    /// 한글 조합 중이면 확정하고 그 글을 저장소에 넘긴다
    static func commitComposition() {
        guard let tv = currentInput, tv.window != nil, tv.hasMarkedText() else { return }
        tv.unmarkText()
        tv.delegate?.textDidChange?(Notification(name: NSText.didChangeNotification, object: tv))
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isSubmit(event) { onSubmit?(); return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if isSubmit(event) { onSubmit?(); return }
        super.keyDown(with: event)
    }

    private func isSubmit(_ event: NSEvent) -> Bool {
        isInput && window?.firstResponder === self && (event.keyCode == 36 || event.keyCode == 76)
            && event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command)
    }
}
