import AppKit
import ImageIO
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// 스크린샷 미리보기 (가이드라인 5.11). 스크린샷이 클립보드(또는 파일)로 들어오면
/// 노치가 상세 카드로 커지며 썸네일과 [복사] [저장] [삭제]를 보여 준다. 썸네일은 끌어서 첨부할 수 있다.
final class ScreenshotMonitor: ObservableObject {
    struct Shot {
        var thumb: CGImage?     // 카드에 그리는 작은 썸네일 (NSImage를 거치지 않아 AppKit 이미지 캐시에 남지 않음)
        var data: Data          // 원본 PNG/TIFF 데이터
        var date: Date
        var fileURL: URL?       // 파일로 저장된 스크린샷일 때
        var pasteboardCount: Int?
        /// 설정 → 테스트의 미리보기 (복사·저장·삭제가 실제로 일어나지 않음)
        var isPreview = false
    }

    @Published private(set) var shot: Shot?
    @Published private(set) var status: String?
    /// 상태가 실패를 알리는 글인지 (아이콘·색)
    private(set) var statusFailed = false

    private let center: ActivityCenter
    private let settings = AppSettings.shared
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var ownChangeCount = -1
    private var timer: Timer?
    private var query: NSMetadataQuery?
    private let startedAt = Date()
    private(set) var lastSaved: URL?
    /// 실제 스크린샷이 들어왔을 때 (화면 녹화 오감지 정리용, AppDelegate가 연결)
    var onCapture: (() -> Void)?
    /// 에어드랍으로 보낸다 (AppDelegate가 트레이의 에어드랍에 연결: 진행률·결과 알림을 같이 쓴다)
    var onAirDrop: (([URL]) -> Void)?
    /// 파일로 저장된 스크린샷을 파일 트레이에 넣는다
    var onTrayFile: ((URL) -> Void)?
    /// 클립보드 스크린샷을 파일 트레이에 보관한다 (PNG, 파일 이름). 실패하면 false
    var onTrayData: ((Data, String) -> Bool)?

    init(center: ActivityCenter) {
        self.center = center
    }

    func start() {
        Self.cleanTemp()
        // ⌘⇧3/4/5 캡처는 스크린샷 도구가 '앱'으로 실행되지 않는 경우가 많아 실행 알림으로는 감지할 수 없다.
        // 클립보드 변경 번호(changeCount)만 0.5초마다 확인한다: 프로세스 간 정수 하나 읽기라 CPU 부담이 거의 없다.
        lastChangeCount = NSPasteboard.general.changeCount
        settings.$screenshotEnabled.combineLatest(settings.$screenshotSource)
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled, source in
                self?.updatePasteboardWatch(enabled && source != .file)
                self?.updateFileQuery(source)
            }
            .store(in: &cancellables)
    }

    private var cancellables = Set<AnyCancellable>()

    private func updatePasteboardWatch(_ on: Bool) {
        if on, timer == nil {
            lastChangeCount = NSPasteboard.general.changeCount
            let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.pollPasteboard() }
            t.tolerance = 0.2
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if !on {
            timer?.invalidate()
            timer = nil
        }
    }

    private func updateFileQuery(_ source: ScreenshotSource) {
        if source == .clipboard {
            query?.stop()
            query = nil
            if let queryObserver { NotificationCenter.default.removeObserver(queryObserver) }
            queryObserver = nil
        } else if query == nil {
            startFileQuery()
        }
    }

    // MARK: - 클립보드 감지

    /// 스크린샷이 클립보드에 넣는 형식은 이미지(PNG·TIFF)뿐이다.
    /// 브라우저·앱에서 복사한 이미지는 URL·HTML·앱 전용 형식이 함께 들어가므로 이것으로 구별한다.
    private static let screenshotTypes: Set<String> = ["public.png", "Apple PNG pasteboard type", "public.tiff",
                                                       "NeXT TIFF v4.0 pasteboard type"]

    private static func looksLikeScreenshot(_ pb: NSPasteboard) -> Bool {
        guard let items = pb.pasteboardItems, items.count == 1, let types = pb.types, !types.isEmpty else { return false }
        return types.allSatisfy { screenshotTypes.contains($0.rawValue) }
    }

    private func pollPasteboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard settings.screenshotEnabled, settings.screenshotSource != .file,
              pb.changeCount != ownChangeCount, Self.looksLikeScreenshot(pb) else { return }
        guard let data = pb.data(forType: .png) ?? pb.data(forType: .tiff) else { return }
        present(Shot(data: data, date: Date(), fileURL: nil, pasteboardCount: pb.changeCount))
    }

    // MARK: - 파일 감지

    private var queryObserver: NSObjectProtocol?

    private func startFileQuery() {
        let q = NSMetadataQuery()
        q.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        q.searchScopes = [RecordingMonitor.saveFolder()]
        queryObserver = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidUpdate, object: q, queue: .main) { [weak self] n in
            guard let self, self.settings.screenshotEnabled, self.settings.screenshotSource != .clipboard else { return }
            let added = n.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? []
            for item in added {
                guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String else { continue }
                let url = URL(fileURLWithPath: path)
                let date = (item.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date) ?? Date()
                guard date > self.startedAt,
                      let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
                      let data = try? Data(contentsOf: url) else { continue }
                self.present(Shot(data: data, date: date, fileURL: url, pasteboardCount: nil))
            }
        }
        q.start()
        query = q
    }

    #if DEV
    /// 개발용: 이미지 파일을 스크린샷처럼 띄운다 (클립보드를 건드리지 않음)
    func debugPresentFile(_ url: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        present(Shot(data: data, date: Date(), fileURL: nil, pasteboardCount: nil))
    }
    #endif

    #if DEV
    /// 개발용: 현재 클립보드 이미지를 스크린샷처럼 띄운다.
    func debugPresentClipboard() {
        let pb = NSPasteboard.general
        guard let data = pb.data(forType: .png) ?? pb.data(forType: .tiff) else { return }
        present(Shot(data: data, date: Date(), fileURL: nil, pasteboardCount: pb.changeCount))
    }
    #endif

    // MARK: - 카드

    private func present(_ s: Shot) {
        // 카드에는 작은 썸네일만 쓴다. 원본은 디코딩하지 않고(전체 화면이면 수십 MB) 저장·복사용 데이터로만 보관하며,
        // 썸네일은 도우미 프로세스가 만들어 작은 PNG로 돌려준다 (본 앱 메모리가 늘지 않음).
        self.shot = s
        if !s.isPreview { onCapture?() }
        let date = s.date
        ImageTool.process(.thumb, s.data) { [weak self] png in
            guard let self, self.shot?.date == date, let png else { return }
            self.shot?.thumb = autoreleasepool { ImageScaler.decode(png) }
        }
        status = nil
        statusFailed = false
        observeCardEnd()
        center.post(NotchActivity(
            kind: .screenshot, priority: ActivityPriority.screenshot, presentation: .detail,
            duration: settings.screenshotAutoClose,
            symbol: "camera.viewfinder", tint: .white, value: .none,
            title: T("스크린샷", "Screenshot"), detailHeight: Self.cardHeight
        ))
    }

    /// 카드에서 노치 아래로 늘어나는 높이
    static let cardHeight: CGFloat = 96

    private var cardWatch: AnyCancellable?

    /// 카드가 저절로 닫혀도(시간 초과) 스크린샷 데이터를 메모리에서 내린다.
    private func observeCardEnd() {
        cardWatch = center.$transient
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] t in
                // 다른 알림(음량 HUD 등)에 잠시 밀려 대기 중이면 스크린샷을 지우지 않는다 (다시 뜬 카드가 빈 채로 먹통이 되던 문제).
                // 값은 늦게 도착하므로 지금 상태로 판단한다 (HUD가 끝나는 순간 nil → 카드 순서로 바뀐다)
                guard let self, t?.kind != .screenshot, self.center.transient?.kind != .screenshot,
                      !self.center.isPending(.screenshot) else { return }
                self.shot = nil
                self.cardWatch = nil
                MemoryGuard.shared.checkSoon()
            }
    }

    private func dismiss(after delay: TimeInterval = 0.8) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.center.transient?.kind == .screenshot else { return }
            self.center.dismissTransient()
            self.shot = nil
            MemoryGuard.shared.checkSoon()   // 스크린샷 작업이 끝나면 메모리 점검
        }
    }

    // MARK: - 동작

    /// 미리보기 카드의 버튼: 실제 파일·클립보드는 건드리지 않고 상태만 보여 준다.
    private func previewOnly(_ label: String) -> Bool {
        guard shot?.isPreview == true else { return false }
        status = label
        dismiss()
        return true
    }

    /// 설정 → 테스트: 가짜 이미지로 스크린샷 카드를 띄운다.
    func presentPreview() {
        let size = 320
        var pixels = [UInt8](repeating: 255, count: size * 200 * 4)
        for y in 0..<200 {
            for x in 0..<size {
                let i = (y * size + x) * 4
                pixels[i] = UInt8(40 + x * 120 / size)
                pixels[i + 1] = UInt8(90 + y * 100 / 200)
                pixels[i + 2] = 200
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cg = CGImage(width: size, height: 200, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return }
        present(Shot(thumb: nil, data: png, date: Date(), fileURL: nil, pasteboardCount: nil, isPreview: true))
    }

    /// 미리보기 카드가 떠 있으면 바로 닫는다.
    func endPreview() {
        guard shot?.isPreview == true else { return }
        if center.transient?.kind == .screenshot { center.dismissTransient() }
        shot = nil
        status = nil
    }

    func copy() {
        if previewOnly(T("복사됨", "Copied")) { return }
        guard let s = shot else { return }
        withPNG(s) { [weak self] png in
            guard let self else { return }
            let pb = NSPasteboard.general
            pb.clearContents()
            if let url = s.fileURL { pb.writeObjects([url as NSURL]) }
            pb.setData(png, forType: .png)
            self.ownChangeCount = pb.changeCount
            self.lastChangeCount = pb.changeCount
            self.status = T("복사됨", "Copied")
            self.dismiss()
        }
    }

    func save() {
        if previewOnly(T("저장됨", "Saved")) { return }
        guard let s = shot else { return }
        let folder = settings.screenshotFolder.isEmpty
            ? FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
            : URL(fileURLWithPath: (settings.screenshotFolder as NSString).expandingTildeInPath)
        let jpeg = settings.screenshotJPEG
        let url = Self.uniqueURL(in: folder, base: Self.fileName(for: s.date), ext: jpeg ? "jpg" : "png")
        let write: (Data?) -> Void = { [weak self] data in
            guard let self else { return }
            if let data, (try? data.write(to: url)) != nil {
                self.lastSaved = url
                self.status = T("저장됨", "Saved")
                self.dismiss()
            } else {
                self.statusFailed = true
                self.status = T("저장 실패", "Save Failed")
            }
        }
        if jpeg { ImageTool.process(.jpeg, s.data, completion: write) } else { withPNG(s, write) }
    }

    func delete() {
        if previewOnly(T("삭제됨", "Deleted")) { return }
        guard let s = shot else { return }
        let pb = NSPasteboard.general
        if let count = s.pasteboardCount, pb.changeCount == count { pb.clearContents() }
        if let url = s.fileURL { NSWorkspace.shared.recycle([url]) }   // 휴지통으로 (영구 삭제 아님)
        status = T("삭제됨", "Deleted")
        dismiss(after: 0.5)
    }

    /// 에어드랍: 파일로 저장된 스크린샷은 그 파일을, 클립보드 스크린샷은 임시 PNG를 보낸다.
    /// 에어드랍 창이 떠야 하므로 카드는 바로 닫는다.
    func airDrop() {
        if previewOnly(T("에어드랍", "AirDrop")) { return }
        guard let s = shot else { return }
        let send: (URL) -> Void = { [weak self] url in
            guard let self else { return }
            self.dismiss(after: 0)
            self.onAirDrop?([url])
        }
        if let url = s.fileURL { send(url); return }
        withPNG(s) { png in
            let url = Self.tempURL(for: s.date)
            if (try? png.write(to: url)) != nil { send(url) }
        }
    }

    /// 파일 트레이: 파일로 저장된 스크린샷은 그 파일을, 클립보드 스크린샷은 트레이가 보관하는 PNG를 넣는다.
    func sendToTray() {
        let done = T("트레이에 넣음", "Added to Tray")
        if previewOnly(done) { return }
        guard let s = shot else { return }
        if let url = s.fileURL {
            onTrayFile?(url)
            status = done
            dismiss()
            return
        }
        withPNG(s) { [weak self] png in
            guard let self else { return }
            if self.onTrayData?(png, Self.fileName(for: s.date) + ".png") == true {
                self.status = done
                self.dismiss()
            } else {
                self.statusFailed = true
                self.status = T("넣지 못함", "Couldn't Add")
            }
        }
    }

    /// 드래그·에어드랍에 쓰는 임시 파일 자리 (스크린샷_년도_월_일_시_분_초.png)
    private static func tempURL(for date: Date) -> URL {
        cleanTemp()
        try? FileManager.default.createDirectory(at: tempFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return tempFolder.appendingPathComponent(fileName(for: date) + ".png")
    }

    /// 스크린샷 임시 폴더 (10분 뒤 정리됨 — 트레이에 붙일 때는 복사본으로 보관한다)
    static var tempFolder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("DynamicMacNotch", isDirectory: true) }
    /// 끌어 놓은 앱·에어드랍이 파일을 다 읽을 시간
    static let tempKeep: TimeInterval = 10 * 60

    /// 화면 내용이 담긴 임시 PNG를 지운다 (새로 만들 때·앱을 켤 때는 10분 지난 것, 앱이 끝날 때는 전부)
    static func cleanTemp(olderThan age: TimeInterval = tempKeep, now: Date = Date()) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: tempFolder.path) else { return }
        for name in names where name.hasSuffix(".png") {
            let url = tempFolder.appendingPathComponent(name)
            let modified = (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
            if now.timeIntervalSince(modified) >= age { try? fm.removeItem(at: url) }
        }
    }

    /// 드래그로 첨부할 임시 파일 (스크린샷_년도_월_일_시_분_초.png).
    func dragProvider() -> NSItemProvider {
        guard let s = shot else { return NSItemProvider() }
        if let url = s.fileURL { return NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        let url = Self.tempURL(for: s.date)
        try? (Self.isPNG(s.data) ? s.data : (ImageTool.processSync(.png, s.data) ?? s.data)).write(to: url)
        return NSItemProvider(contentsOf: url) ?? NSItemProvider()
    }

    // MARK: - 파일 이름·인코딩

    /// 스크린샷_년도_월_일_시_분_초 (24시간제, 두 자리 0 채움)
    static func fileName(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy_MM_dd_HH_mm_ss"
        return T("스크린샷_", "Screenshot_") + f.string(from: date)
    }

    static func uniqueURL(in folder: URL, base: String, ext: String) -> URL {
        var url = folder.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base)_\(n).\(ext)")
            n += 1
        }
        return url
    }

    private static func isPNG(_ data: Data) -> Bool { data.starts(with: [0x89, 0x50, 0x4E, 0x47]) }

    /// PNG 데이터 (이미 PNG면 그대로, TIFF 등은 도우미 프로세스가 변환)
    private func withPNG(_ s: Shot, _ completion: @escaping (Data) -> Void) {
        if Self.isPNG(s.data) { completion(s.data); return }
        ImageTool.process(.png, s.data) { completion($0 ?? s.data) }
    }
}

/// 노치 상세 카드 안의 스크린샷 미리보기.
struct ScreenshotCard: View {
    static let emptyImage: CGImage = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                                               space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    @ObservedObject var monitor: ScreenshotMonitor
    @ObservedObject private var settings = AppSettings.shared
    var notchSize: CGSize

    init(monitor: ScreenshotMonitor, notchSize: CGSize) {
        self.monitor = monitor
        self.notchSize = notchSize
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchSize.height)
            // 왼쪽 여백 = 썸네일과 버튼 사이 = 오른쪽 여백 (남는 폭을 세 칸이 똑같이 나눈다)
            HStack(spacing: 0) {
                Spacer(minLength: Self.minGap)
                if let shot = monitor.shot {
                    // 테두리는 이미지에 붙인다
                    Image(decorative: shot.thumb ?? Self.emptyImage, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.15)))
                        .onDrag { monitor.dragProvider() }
                        .help(T("끌어서 다른 앱에 첨부", "Drag to attach in another app"))
                        .frame(maxWidth: Self.thumbMaxWidth, maxHeight: Self.gridHeight)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: Self.minGap)
                }
                Group {
                    if let status = monitor.status {
                        Label(status, systemImage: monitor.statusFailed ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(monitor.statusFailed ? .red : .green)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Grid(horizontalSpacing: Self.buttonGap, verticalSpacing: Self.buttonGap) {
                            GridRow {
                                action("doc.on.doc", T("복사", "Copy")) { monitor.copy() }
                                action("square.and.arrow.down", T("저장", "Save")) { monitor.save() }
                            }
                            GridRow {
                                if settings.effectiveScreenshotSend == .tray {
                                    action("tray.and.arrow.down", T("트레이", "Tray")) { monitor.sendToTray() }
                                } else {
                                    action("dot.radiowaves.left.and.right", T("에어드랍", "AirDrop")) { monitor.airDrop() }
                                }
                                action("trash", T("삭제", "Delete"), tint: .red) { monitor.delete() }
                            }
                        }
                    }
                }
                .frame(width: Self.gridWidth, height: Self.gridHeight)
                Spacer(minLength: Self.minGap)
            }
            .frame(height: Self.gridHeight)
            // 위아래 여백을 같게: 카드 높이(96) = 위 14 + 버튼 두 줄 68 + 아래 14.
            // 상세 카드는 위쪽 모서리(topRadius 13)만큼 몸통이 안쪽으로 들어가 있어 그만큼 비운다
            .padding(.horizontal, 13)
            .padding(.vertical, (ScreenshotMonitor.cardHeight - Self.gridHeight) / 2)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: monitor.status)
        }
    }

    private static let minGap: CGFloat = 14
    private static let thumbMaxWidth: CGFloat = 130
    private static let buttonGap: CGFloat = 8
    private static let buttonHeight: CGFloat = 30
    private static let buttonWidth: CGFloat = 86
    private static let gridHeight = buttonHeight * 2 + buttonGap
    private static let gridWidth = buttonWidth * 2 + buttonGap

    /// 아이콘과 이름이 한 줄인 알약 버튼 (2×2로 놓는다)
    private func action(_ symbol: String, _ title: String, tint: Color = .white, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(tint)
            .frame(width: Self.buttonWidth, height: Self.buttonHeight)
            .background(Color.white.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
