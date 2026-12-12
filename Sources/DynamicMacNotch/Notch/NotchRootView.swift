import SwiftUI

/// 노치 패널의 루트 뷰. 검은 NotchShape가 상태에 따라 스프링으로 변형되고,
/// 그 안의 콘텐츠가 블러 전환으로 나타난다.
/// 3단계 기능 묶음 (뷰에서 기능별 화면을 그릴 때 사용).
struct NotchFeatures {
    let media: MediaController
    let screenshot: ScreenshotMonitor
    let recording: RecordingMonitor
    let tray: TrayStore
    let calendar: CalendarController
    let call: CallMonitor
    let usage: UsageStore
    let memo: MemoStore
    let chat: ChatStore
    let translate: TranslateStore
}

struct NotchRootView: View {
    @ObservedObject var vm: DisplayNotchState
    let timer: TimerController
    let features: NotchFeatures
    var openSettings: () -> Void

    var body: some View {
        let size = vm.displaySize
        let state = vm.state
        let shape = NotchShape(topRadius: vm.topRadius, bottomRadius: vm.bottomRadius)

        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                shape
                    .fill(Color.black)
                    .frame(width: size.width, height: size.height)
                    .opacity(vm.missionControlHidden && vm.reduceMotion ? 0 : 1)
                    .shadow(color: .black.opacity(state == .expanded || state == .detail ? 0.4 : 0), radius: 14, y: 6)

                ZStack(alignment: .topLeading) {
                    content(state: state)
                        .frame(width: size.width, height: size.height, alignment: .top)
                    mediaArtLayer
                }
                    .opacity(vm.missionControlHidden ? 0 : 1)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    // 사라지는 중인 이전 내용도 노치 도형 밖으로 삐져나오지 않게 한 묶음으로 잘라낸다.
                    .compositingGroup()
                    .clipShape(shape)
            }
            // 트레이 파일을 끄는 동안 노치 전체가 드롭을 받는다: 여백에 놓아도 아래 창(Finder 등)으로 떨어지지 않는다
            .onDrop(of: vm.shared.trayItemDragActive ? [.fileURL] : [], isTargeted: nil) { _ in false }
            .overlay(alignment: vm.fileDragBarOnLeft ? .topLeading : .topTrailing) {
                if vm.fileDragOtherPage != nil {
                    let inset = DisplayNotchState.fileDragBarZone - vm.topRadius
                    // 막대 아래 끝: 트레이는 아래 모서리 곡선이 끝나는 곳(옆면과 만나는 곳), 채팅은 그곳과 하단의 중간
                    let bottomInset = vm.homeOption == .chat ? vm.bottomRadius / 2 : vm.bottomRadius
                    FileDragBar(vm: vm, length: size.height - vm.notchSize.height - bottomInset)
                        .offset(x: vm.fileDragBarOnLeft ? -inset : inset, y: vm.notchSize.height)
                        .transition(.opacity)
                }
            }
            .modifier(ShakeEffect(animatableData: vm.shakeTrigger))
            .scaleEffect(x: vm.stretch.width, y: vm.stretch.height, anchor: .top)

            // 페이지 점: 확장된 노치 바깥 아래에 따로 떠 있다.
            if state == .expanded, vm.expandedPage == .home {
                PageDots(vm: vm)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.8), in: Capsule())
                    .transition(.opacity.combined(with: .scale(scale: 0.5, anchor: .top)))
            } else if vm.showsPersistentDots {
                // 상시 표시 항목 팝업: 같은 모양의 점으로 다른 상시 항목을 넘겨 본다
                PersistentDots(vm: vm)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.8), in: Capsule())
                    .transition(.opacity.combined(with: .scale(scale: 0.5, anchor: .top)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(vm.stateAnimation, value: state)
        .animation(vm.isRetracting ? vm.stateAnimation : (vm.animationOverride ?? vm.openSpring), value: vm.targetSize)
        .animation(vm.valueSpring, value: vm.displayed?.value)
        .environment(\.colorScheme, .dark)
    }

    /// 상태가 바뀌어도 사라지지 않는 단 하나의 앨범아트.
    /// 컴팩트(19pt) ↔ 상세 카드(36pt) ↔ 음악 팝업(50pt) 사이를 위치·크기만 바뀌며 이어서 움직인다.
    @ViewBuilder
    private var mediaArtLayer: some View {
        if let rect = vm.mediaArtRect, features.media.artwork != nil {
            let inMediaPage = vm.state == .expanded && vm.expandedPage == .activity(.media)
            // 상시 항목을 점·스와이프로 넘길 때는 음악 팝업의 다른 내용과 같은 거리·방향으로 밀려나고 들어온다
            let shift = vm.mediaArtPageShift
            let pageWidth = vm.displaySize.width - 2 * (vm.topRadius + 22)
            // 확장된 음악 팝업에서만 곡이 바뀔 때 앨범아트가 돌아간다 (곡 변경 알림 팝업에서는 안 함)
            MediaArtView(media: features.media, size: rect.size, flipEnabled: inMediaPage && !vm.reduceMotion)
                // 좌우로 쓸어 곡을 넘길 때 팝업의 글자·아이콘과 함께 움직인다
                .blur(radius: shift == 0 ? 0 : 6)
                .opacity(shift == 0 ? 1 : 0)
                .offset(x: rect.minX + shift * pageWidth + (inMediaPage ? vm.swipeOffset : 0), y: rect.minY)
                .allowsHitTesting(false)
                .transition(.opacity.animation(.easeOut(duration: 0.15)))
        }
    }

    @ViewBuilder
    private func content(state: NotchState) -> some View {
        // 줄어드는 전환이면 제자리 등장, 커지는 전환이면 노치에서 바깥으로 퍼지며 등장
        let appear: AnyTransition = vm.isShrinking(to: vm.targetSize) ? .notchContentInPlace : .notchContent
        switch state {
        case .idle:
            Color.clear
        case .compact:
            if let a = vm.displayed {
                CompactActivityView(activity: a, notchSize: vm.notchSize)
                    .id(a.kind)
                    .transition(appear)
            }
        case .detail:
            if let a = vm.displayed {
                Group {
                    if a.kind == .screenshot {
                        ScreenshotCard(monitor: features.screenshot, notchSize: vm.notchSize)
                    } else if a.kind == .call {
                        CallIncomingCard(monitor: features.call, activity: a, notchSize: vm.notchSize)
                    } else {
                        DetailActivityView(activity: a, notchSize: vm.notchSize)
                    }
                }
                .id(a.id)
                .transition(appear)
            }
        case .expanded:
            ExpandedView(vm: vm, timer: timer, features: features, openSettings: openSettings)
                .transition(.notchContent)
        }
    }
}

/// 파일을 든 동안 노치 옆에 뜨는 세로 막대 (아래 페이지 점과 같은 굵기). 커서가 닿으면 다른 화면으로 넘어간다.
private struct FileDragBar: View {
    @ObservedObject var vm: DisplayNotchState
    /// 막대 바탕의 길이
    var length: CGFloat

    private let targetedState = State(initialValue: false)

    var body: some View {
        Capsule()
            .fill(Color.white.opacity(targetedState.wrappedValue ? 0.95 : 0.7))
            .frame(width: 6, height: max(length - 12, 6))
            .frame(width: DisplayNotchState.fileDragBarThickness, height: length)
            .background(Color.black.opacity(0.8), in: Capsule())
            .padding(vm.fileDragBarOnLeft ? .trailing : .leading, DisplayNotchState.fileDragBarGap)
            .frame(width: DisplayNotchState.fileDragBarZone, alignment: vm.fileDragBarOnLeft ? .trailing : .leading)
            .contentShape(Rectangle())
            .help(vm.fileDragOtherPage?.title ?? "")
            .onDrop(of: [.fileURL], isTargeted: Binding(get: { targetedState.wrappedValue }, set: { targeted in
                targetedState.wrappedValue = targeted
                if targeted { vm.switchFileDragPage() }
            })) { _ in false }
    }
}

/// 확장 상태: 노치 폭 그대로 아래로 커진 영역에 한 페이지씩 표시한다.
struct ExpandedView: View {
    @ObservedObject var vm: DisplayNotchState
    let timer: TimerController
    let features: NotchFeatures
    var openSettings: () -> Void

    private var pages: HomePages {
        HomePages(
            camera: AnyView(CameraPage(vm: vm)),
            usage: AnyView(UsagePage(store: features.usage, openSettings: openSettings)),
            memo: AnyView(MemoPage(store: features.memo,
                                   active: vm.state == .expanded && vm.expandedPage == .home && vm.homeOption == .memo)),
            calendar: AnyView(CalendarPage(calendar: features.calendar)),
            tray: AnyView(TrayPage(store: features.tray, vm: vm)),
            chat: AnyView(ChatPage(store: features.chat,
                                   active: vm.state == .expanded && vm.expandedPage == .home && vm.homeOption == .chat,
                                   collapse: { vm.collapse() }, openSettings: openSettings,
                                   setInputExtra: { vm.shared.chatInputExtra = $0 },
                                   fileDragging: vm.isFileDragging,
                                   onFilesDropped: { vm.endFileDrag(dropped: true) })),
            resource: AnyView(ResourcePage()),
            translate: AnyView(TranslatePage(store: features.translate,
                                             active: vm.state == .expanded && vm.expandedPage == .home && vm.homeOption == .translate))
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: vm.notchSize.height)   // 카메라 영역
            Group {
                switch vm.expandedPage {
                case .home:
                    HomePager(vm: vm, timer: timer, pages: pages)
                case .activity(let kind):
                    activityPage(kind)
                        .id(kind)
                        .offset(x: vm.swipeOffset)
                        .transition(vm.showsPersistentDots ? HomePager.pageTransition(forward: vm.pageForward) : .opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // 모든 확장 팝업 공통 여백 (음악 팝업 기준): 팝업 크기는 그대로, 글자·아이콘만 안쪽으로
            .padding(.horizontal, vm.topRadius + 22)
            .padding(.top, 6)
            .padding(.bottom, 22)
            .clipped()
        }
    }

    @ViewBuilder
    private func activityPage(_ kind: ActivityKind) -> some View {
        switch kind {
        case .timer:
            TimerPage(timer: timer)
        case .media:
            MediaPage(media: features.media, volumeShown: vm.mediaVolumeShown) { vm.toggleMediaVolume() }
        case .recording:
            RecordingPage(monitor: features.recording)
        case .call:
            CallPage(monitor: features.call)
        case .aiUsage:
            UsagePage(store: features.usage, openSettings: openSettings)
        case .resource:
            ResourcePage()
        case .update:
            UpdateNotesPage()
        case .agentAsk:
            AgentAskPage(store: .shared)
        case .agentLive:
            AgentLivePage(store: .shared)
        case .download:
            if let a = vm.displayed, a.kind == .download {
                DownloadPage(activity: a)
            }
        default:
            // 전용 화면이 없는 상시 항목(핫스팟·집중 모드 등)은 내용을 크게 보여 준다.
            // 알림은 확장 화면 대신 상세 카드로 표시한다.
            if let a = vm.center.orderedPersistent.first(where: { $0.kind == kind }) {
                PersistentInfoPage(activity: a)
            }
        }
    }
}

