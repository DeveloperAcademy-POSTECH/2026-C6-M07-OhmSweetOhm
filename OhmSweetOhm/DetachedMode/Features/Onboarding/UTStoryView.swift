import SwiftUI

/// A stays explicit so every fresh launch can start a new UT session.
nonisolated enum UTLaunchStage {
    case splash, selection, tutorial, tutorialConnection, onboarding, naming, story, attachmentGuide, home

    var next: Self {
        switch self {
        case .splash: .selection
        case .selection: .tutorial
        case .tutorial: .tutorialConnection
        case .tutorialConnection: .attachmentGuide
        case .onboarding: .naming
        case .naming: .story
        case .story: .attachmentGuide
        case .attachmentGuide, .home: .home
        }
    }
}

nonisolated enum YangpacaStoryPage: Int, CaseIterable {
    case lonely, bambooWalk, peeking, firstMeeting
    case happyWalk, holdingSeed, plantingSeed, growingCarrot, happyMemory

    var imageName: String {
        switch self {
        case .lonely: "StoryLonelyYangpaca"
        case .bambooWalk: "StoryBambooWalk"
        case .peeking: "StoryPeeking"
        case .firstMeeting: "StoryFirstMeeting"
        case .happyWalk: "StoryHappyWalk"
        case .holdingSeed: "StoryHoldingSeed"
        case .plantingSeed: "StoryPlantingSeed"
        case .growingCarrot: "StoryGrowingCarrot"
        case .happyMemory: "StoryHappyMemory"
        }
    }

    var dialogue: String {
        switch self {
        case .lonely:
            "하늘섬의 작은 알파카는\n목과 팔다리가 짧다는 이유로\n친구들에게 따돌림을 당했어요."
        case .bambooWalk:
            "속상한 마음을 숨기고 싶어\n작은 알파카는 대나무 숲 깊숙이 들어갔어요."
        case .peeking:
            "그런데 숲속에\n인간 세상으로 이어지는 길이 있었어요.\n그 너머에서 한 사람을 만났죠."
        case .firstMeeting:
            "“너는 양파카야.”\n그 사람은 이름을 지어주고,\n자신의 고민을 들려주었어요."
        case .happyWalk:
            "양파카는 말은 못했지만, 나와 함께\n보낸 시간과 꼭 안아주던 따뜻함이\n돌아오는 내내 떠올랐어요."
        case .holdingSeed:
            "‘이 따뜻함을 잊고 싶지 않아.’\n양파카는 작은 돌멩이에\n그날의 기억을 새겼어요."
        case .plantingSeed:
            "양파카는 추억을 새긴 돌멩이를\n자기 집 앞의 밭에\n소중히 묻어두었어요."
        case .growingCarrot:
            "며칠 뒤, 돌멩이를 묻은 자리에서\n당근이 쑥 자라났어요.\n함께한 기억을 품은 당근이었죠."
        case .happyMemory:
            "당근을 한 입 베어 물었어요.\n그러자 그날의 기억이 눈앞에 펼쳐졌어요.\n함께 나눈 추억으로 자란 거예요."
        }
    }

}

nonisolated enum UTStoryChapter {
    case introduction, afterInteraction, fullStory

    var pages: [YangpacaStoryPage] {
        switch self {
        case .introduction: [.lonely, .bambooWalk, .peeking, .firstMeeting]
        case .afterInteraction: [.happyWalk, .holdingSeed, .plantingSeed, .growingCarrot, .happyMemory]
        case .fullStory: YangpacaStoryPage.allCases
        }
    }

    var completionHint: String {
        switch self {
        case .introduction, .fullStory: "누르면 아이폰 부착 안내가 나와요"
        case .afterInteraction: "누르면 이야기를 마치고 홈으로 이동해요"
        }
    }
}

struct UTSelectionView: View {
    var onStartA: () -> Void
    var onStartB: () -> Void
    var onSkipOnboarding: () -> Void

    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            Text("양파카 UT")
                .font(.title2.bold())
                .foregroundStyle(Colors.Text.primary)
            Button(action: onStartA) {
                Text("A : 양파카 튜토리얼")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(.white)
                    .background(Colors.Orange.main, in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ut-start-a")
            Button(action: onStartB) {
                Text("B : 서사 설명 후 핵심 설명")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(.white)
                    .background(Colors.Orange.main, in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ut-start-b")
            Button(action: onSkipOnboarding) {
                Text("디버깅 (패스)")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(.white)
                    .background(Colors.Text.primary, in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .accessibilityHint("온보딩을 완료한 상태로 저장하고 반복 사용 홈 화면으로 이동해요")
            .accessibilityIdentifier("ut-skip-onboarding")
            Spacer()
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Colors.guidingBackground.ignoresSafeArea())
        .preferredColorScheme(.light)
    }
}

/// Illustrated dialogue cards shared by the opening and post-interaction stories.
struct UTStoryView: View {
    var onBack: () -> Void = {}
    var chapter = UTStoryChapter.introduction
    var onFinished: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageIndex = 0
    @State private var hasFinished = false

    private var page: YangpacaStoryPage { chapter.pages[pageIndex] }
    private var isLastPage: Bool { pageIndex == chapter.pages.count - 1 }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Image(page.imageName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .accessibilityHidden(true)
                    .id(page)
                    .transition(.opacity)

                Button(action: advance) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityHidden(true)

                Button(action: advance) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(page.dialogue)
                            .font(.system(size: 15, weight: .semibold))
                            .lineSpacing(5)
                            .foregroundStyle(Colors.Text.secondary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .id(page)
                        HStack {
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(Colors.Orange.main.opacity(0.8))
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, minHeight: 138, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24))
                    .contentShape(RoundedRectangle(cornerRadius: 24))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(page.dialogue)
                .accessibilityValue("\(pageIndex + 1)/\(chapter.pages.count)")
                .accessibilityHint(isLastPage ? chapter.completionHint : "누르면 다음 이야기가 나와요")
                .accessibilityIdentifier("ut-story-next")
                .padding(.horizontal, 28)
                .padding(.bottom, max(30, geometry.safeAreaInsets.bottom + 12))
                VStack {
                    HStack {
                        OnboardingBackButton(identifier: "ut-story-back") {
                            if pageIndex > 0 { pageIndex -= 1 } else { onBack() }
                        }
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.leading, 16).padding(.top, max(geometry.safeAreaInsets.top, 60) + 10)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.3), value: page)
    }

    private func advance() {
        guard !hasFinished else { return }
        if !isLastPage {
            pageIndex += 1
        } else {
            hasFinished = true
            onFinished()
        }
    }
}

#Preview("UT 모드 선택") {
    UTSelectionView(onStartA: {}, onStartB: {}, onSkipOnboarding: {})
}

#Preview("양파카 서사") {
    UTStoryView(onFinished: {})
}
