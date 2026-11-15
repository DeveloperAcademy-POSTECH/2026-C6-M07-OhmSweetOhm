import SwiftUI

/// The opening three panels in Figma's tutorial section (5117:39249).
struct TutorialOnboardingView: View {
    var onBack: (() -> Void)?
    var onFinished: () -> Void
    @State private var page = 0
    @State private var hasFinished = false

    init(initialPage: Int = 0, onBack: (() -> Void)? = nil, onFinished: @escaping () -> Void) {
        self.onBack = onBack
        self.onFinished = onFinished
        _page = State(initialValue: min(2, max(0, initialPage)))
    }

    private var dialogue: String {
        switch page {
        case 0: "해가 지는 저녁 하늘에서 번쩍!\n하고 무언가가 떨어졌어요"
        case 1: "쾅!\n“내가 갑자기 왜 여기로 온거지?\n여긴 어디지?”"
        default: "“으윽....너무 어두워서 아무것도\n보이지 않아! 몸도 못 움직이겠어.\n누가 나 좀 도와줘”"
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if page == 1 {
                    Color.black
                    TutorialGIFView(resource: "TutorialImpact", loops: false)
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                        .accessibilityHidden(true)
                } else if page == 2 {
                    Color.black
                    TutorialEyesView()
                        .frame(width: geo.size.width * 0.85)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.423)
                        .accessibilityHidden(true)
                } else {
                    Image("TutorialSky").resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                        .accessibilityHidden(true)
                    TutorialGIFView(resource: "TutorialWarpArrival")
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                        .accessibilityHidden(true)
                }

                Button(action: advance) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityHidden(true)

                VStack {
                    Spacer()
                    Button(action: advance) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("양파카 이야기")
                                .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Colors.Orange.main, in: Capsule())
                                .padding(.leading, 17).zIndex(1)
                            VStack(alignment: .leading, spacing: 12) {
                                Text(dialogue).font(.system(size: 16, weight: .bold))
                                    .lineSpacing(5).foregroundStyle(Colors.Text.secondary)
                                    .lineLimit(nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                HStack {
                                    Spacer()
                                    Image("TutorialNext").resizable().scaledToFit().frame(width: 10, height: 10)
                                        .rotationEffect(.degrees(90))
                                }
                            }
                            .padding(.horizontal, 28).padding(.top, 34).padding(.bottom, 20)
                            .frame(minHeight: 147)
                            .background { Image("TutorialDialogue").resizable() }
                            .padding(.top, -17)
                        }
                        // Reserve the full dialogue height, including wrapped lines,
                        // before the bottom-aligned stack distributes its space.
                        .fixedSize(horizontal: false, vertical: true)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(dialogue)
                    .accessibilityValue("\(page + 1)/3")
                    .accessibilityHint(page == 2 ? "양파카 연결 안내로 이동해요" : "다음 이야기로 이동해요")
                    .accessibilityIdentifier("tutorial-story-next")
                    .padding(.horizontal, 30)
                    .padding(.bottom, max(geo.safeAreaInsets.bottom + 20, geo.size.height * 0.083))
                }
                VStack {
                    HStack {
                        if page > 0 || onBack != nil {
                            OnboardingBackButton { if page > 0 { page -= 1 } else { onBack?() } }
                        }
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.leading, 16).padding(.top, max(geo.safeAreaInsets.top, 60) + 10)
            }
            .frame(width: geo.size.width, height: geo.size.height).clipped()
        }
        .ignoresSafeArea().statusBarHidden().preferredColorScheme(.light)
        // TEMP-ONBOARDING-DEBUG
        #if DEBUG
        .overlay(alignment: .topTrailing) {
            OnboardingDebugNextButton(action: advance).padding(.top, 70).padding(.trailing, 20)
        }
        #endif

    }
    private func advance() {
        guard !hasFinished else { return }
        if page < 2 { page += 1 } else { hasFinished = true; onFinished() }
    }
}

struct TutorialConnectionView: View {
    var onBack: () -> Void = {}
    var onFinished: () -> Void
    @EnvironmentObject private var device: DeviceConnectionManager

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("양파카가 세상을 볼 수 있게\n블루투스로 연결해 주세요")
                    .font(.title3.bold()).multilineTextAlignment(.center).padding(24)
                ConnectionView(manager: device)
                Button("양파카에게 아이폰 붙이기", action: onFinished)
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!device.state.isReady).padding(20)
                    .accessibilityIdentifier("tutorial-connection-next")
                // TEMP-ONBOARDING-DEBUG
                #if DEBUG
                OnboardingDebugNextButton(title: "연결 없이 넘어가기 (디버그)", action: onFinished)
                    .padding(.bottom, 20)
                    .accessibilityIdentifier("tutorial-connection-skip-debug")
                #endif
            }
            .navigationTitle("양파카 연결")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { OnboardingBackButton(action: onBack) }
            }
        }
    }
}
