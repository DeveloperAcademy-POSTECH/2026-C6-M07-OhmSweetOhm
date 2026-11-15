import SwiftUI

/// Native controls above the dim layer remain the only available next steps.
struct HomeReturnTutorialOverlay: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var poofSound = IdleVoicePlayer()
    let step: HomeReturnJourney.Step
    let size: CGSize
    let topInset: CGFloat
    let memories: [Memory]
    let background: HomeBackgroundStyle
    let onPoofFinished: () -> Void
    let onNextThought: () -> Void
    let onRetryDiary: () -> Void
    let onOpenMemory: () -> Void
    let onOpenCabinet: () -> Void
    let wish: WarpWish?
    let wishMessage: String
    let onOpenWish: () -> Void

    private func advanceStep() {
        switch step {
        case .poof: onPoofFinished()
        case .returned, .saveMemory, .diary: onNextThought()
        case .orb: onOpenMemory()
        case .cabinet: onOpenCabinet()
        case .wishlist: onOpenWish()
        default: break
        }
    }

    private var latestMemory: Memory? { Memory.latestCreated(in: memories) }

    private var scale: CGFloat { max(size.width / 852, size.height / 1846) }
    private var ox: CGFloat { (size.width - 852 * scale) / 2 }
    private var stageOy: CGFloat { (size.height - 1846 * scale) / 2 + HomeWorldView.worldShift * scale }

    var body: some View {
        ZStack {
            // Capture outside taps so the highlighted step cannot be bypassed.
            Color.black.opacity(step == .orb || step == .cabinet || step == .wishlist ? 0.8 : 0.001)
                .contentShape(Rectangle())
                .onTapGesture {}
            switch step {
            case .poof:
                TutorialGIFView(resource: "TutorialPoof", loops: false, onFinished: onPoofFinished,
                    onStarted: { poofSound.playResource("YangpacaPoof") { _ in } })
                    .scaledToFit()
                    .frame(width: size.width * 426 / 402, height: size.width * 426 / 402)
                    .position(x: size.width * 245 / 402, y: size.height * 673 / 874)
                    .allowsHitTesting(false)
            case .returned, .saveMemory:
                HomeSpeechBubblePlacement(size: size) { _ in
                    TutorialThoughtBubbleView(second: step == .saveMemory, onNext: onNextThought)
                }
            case .diary:
                HomeSpeechBubblePlacement(size: size) { width in
                    VStack(spacing: 16) {
                        LatestMemoryBubbleView(memory: latestMemory, width: width,
                            onSelectMemory: { _ in onNextThought() })
                        if latestMemory?.hasSavedDiary != true {
                            if latestMemory?.diaryError != nil {
                                Button("관찰일지 다시 만들기", action: onRetryDiary)
                                    .buttonStyle(.borderedProminent).tint(Palette.orange)
                            } else {
                                ProgressView().tint(Palette.orange)
                            }
                        }
                    }
                }
            case .orb:
                CharacterStageView(scale: scale, ox: ox, oy: stageOy + background.characterOffsetY * scale,
                    memories: memories, isPlaying: false,
                    showsCompletedMemory: true)
                    .allowsHitTesting(false).accessibilityHidden(true)
                Text("양파카의 구슬을 터치하면\n저장된 기억을 볼 수 있어요")
                    .font(.system(size: 18, weight: .bold)).lineSpacing(5)
                    .foregroundStyle(.white).multilineTextAlignment(.center)
                    .position(x: size.width * 0.48, y: size.height * 0.43)
                Image("TutorialOrbArrow").resizable().scaledToFit()
                    .frame(width: size.width * 0.12, height: size.height * 0.27)
                    .position(x: size.width * 0.82, y: size.height * 0.57)
                    .accessibilityHidden(true)
                Button(action: onOpenMemory) { Color.clear.contentShape(Rectangle()) }
                    .frame(width: CharacterPlacement.orbWidth * scale, height: CharacterPlacement.orbHeight * scale)
                    .position(x: ox + (CharacterPlacement.homeX + CharacterPlacement.orbOffsetX) * scale + CharacterPlacement.orbHorizontalOffset,
                              y: stageOy + (CharacterPlacement.homeGroundY + CharacterPlacement.orbOffsetY) * scale + CharacterPlacement.orbVerticalOffset)
                    .accessibilityLabel("양파카의 기억 구슬 열기")
                    .accessibilityHint("구슬을 터치하면 저장된 기억을 볼 수 있어요")
                    .accessibilityIdentifier("tutorial-open-memory-orb")
            case .cabinet:
                Text("구슬보관함에서 저장된\n모든 구슬을 확인할 수 있어요")
                    .font(.system(size: 18, weight: .bold)).lineSpacing(5)
                    .foregroundStyle(.white).multilineTextAlignment(.center)
                    .position(x: size.width * 0.52, y: size.height * 0.43)
                Button(action: onOpenCabinet) {
                    StickerIconView(asset: "CabinetButton", width: 64)
                        .frame(width: 76, height: 70).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: 52, y: topInset + 109)
                .accessibilityLabel("구슬보관함 열기")
                .accessibilityIdentifier("tutorial-open-cabinet")
                Image("TutorialCabinetArrow").resizable().scaledToFit()
                    .scaleEffect(x: 1, y: -1)
                    .frame(width: size.width * 0.28, height: size.height * 0.18)
                    .position(x: size.width * 0.34, y: topInset + 173)
                    .accessibilityHidden(true)
            case .wishlist:
                Text("피지컬 디바이스에 부착했을 때\n양파카가 나와 함께해보고\n싶은 위시리스트가 있어요")
                    .font(.system(size: 18, weight: .bold)).lineSpacing(5)
                    .foregroundStyle(.white).multilineTextAlignment(.center)
                    .position(x: size.width * 0.49, y: size.height * 0.28)
                Image("TutorialOrbArrow").resizable().scaledToFit()
                    .frame(width: size.width * 0.10, height: size.height * 0.12)
                    .rotationEffect(.degrees(-20))
                    .position(x: size.width * 0.88, y: size.height * 0.35)
                    .accessibilityHidden(true)
                HomeSpeechBubblePlacement(size: size) { _ in
                    WishSpeechBubbleView(wish: wish, message: wishMessage, onOpen: onOpenWish)
                }
            default: EmptyView()
            }
            if step != .orb && step != .diary {
                Button(action: advanceStep) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityHidden(true)
            }

        }
        .frame(width: size.width, height: size.height)
        .accessibilityAddTraits(.isModal)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { poofSound.stop() }
        }
        .onDisappear { poofSound.stop() }
    }
}

struct TutorialThoughtBubbleView: View {
    let second: Bool
    let onNext: () -> Void
    private var message: String {
        second ? "너무 재밌는 경험이었어...!\n이건 기록해야돼!" : "오, 다시 돌아왔다...!"
    }
    var body: some View {
        Button(action: onNext) {
            HomeSpeechBubbleLayout(title: "양파카의 혼잣말", message: message,
                                   showsNextIndicator: true)
        }
        .foregroundStyle(Palette.ink)
        .buttonStyle(.plain)
        .accessibilityLabel("양파카의 혼잣말, " + message)
        .accessibilityHint("터치하면 다음 단계로 진행해요")
        .accessibilityIdentifier(second ? "tutorial-thought-two" : "tutorial-thought-one")
    }
}
