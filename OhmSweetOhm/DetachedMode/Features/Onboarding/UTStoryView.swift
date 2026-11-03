import SwiftUI

/// A stays explicit so every fresh launch can start a new UT session.
nonisolated enum UTLaunchStage {
    case splash, selection, onboarding, naming, story, attachmentGuide, home

    var next: Self {
        switch self {
        case .splash: .selection
        case .selection: .onboarding
        case .onboarding: .naming
        case .naming: .story
        case .story: .attachmentGuide
        case .attachmentGuide, .home: .home
        }
    }
}

nonisolated enum YangpacaStoryPage: Int, CaseIterable {
    case lonely, bambooWalk, peeking, firstMeeting

    var imageName: String {
        switch self {
        case .lonely: "StoryLonelyYangpaca"
        case .bambooWalk: "StoryBambooWalk"
        case .peeking: "StoryPeeking"
        case .firstMeeting: "StoryFirstMeeting"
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
        }
    }

    var next: Self? { Self(rawValue: rawValue + 1) }
}

struct UTSelectionView: View {
    var onStartA: () -> Void

    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            Text("양파카 UT")
                .font(.title2.bold())
                .foregroundStyle(Colors.Text.primary)
            Button(action: onStartA) {
                Text("A : 핵심 경험 후 서사")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(.white)
                    .background(Colors.Orange.main, in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ut-start-a")
            Spacer()
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Colors.guidingBackground.ignoresSafeArea())
        .preferredColorScheme(.light)
    }
}

/// Four illustrated dialogue cards, advanced by the participant at their own pace.
struct UTStoryView: View {
    var onFinished: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = YangpacaStoryPage.lonely
    @State private var hasFinished = false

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
                .accessibilityValue("\(page.rawValue + 1)/\(YangpacaStoryPage.allCases.count)")
                .accessibilityHint(page.next == nil ? "누르면 아이폰 부착 안내가 나와요" : "누르면 다음 이야기가 나와요")
                .accessibilityIdentifier("ut-story-next")
                .padding(.horizontal, 28)
                .padding(.bottom, max(30, geometry.safeAreaInsets.bottom + 12))
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.3), value: page)
    }

    private func advance() {
        guard !hasFinished else { return }
        if let next = page.next {
            page = next
        } else {
            hasFinished = true
            onFinished()
        }
    }
}

#Preview("A UT 선택") {
    UTSelectionView(onStartA: {})
}

#Preview("양파카 서사") {
    UTStoryView(onFinished: {})
}
