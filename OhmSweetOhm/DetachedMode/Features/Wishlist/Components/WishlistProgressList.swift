import SwiftUI

struct WishlistProgressList: View {
    let selectedIndex: Int
    let wish: WarpWish
    let completed: Bool
    let greetingCompletedSteps: Int
    var unit: CGFloat = 1

    var body: some View {
        VStack(spacing: 17 * unit) {
            if selectedIndex == 1 {
                WishlistTaskRow(
                    title: "좋아하는 색 물어보기",
                    subtitle: "난 주황색을 좋아하는데...\n지구인은 무슨 색을 좋아할까?",
                    done: completed, unit: unit)
                WishlistTaskRow(
                    title: "좋아하는 음식 알아내기",
                    subtitle: "당근이라는거... 되게 맛있던데, 지구인은 당근을 좋아할까?",
                    done: completed, unit: unit)
                WishlistTaskRow(
                    title: "좋아하는 계절 물어보기",
                    subtitle: "지구에는 사계절이 있다던데\n어느 계절을 제일 좋아할까?",
                    done: completed, unit: unit)
            } else {
                WishlistTaskRow(
                    title: selectedIndex == 0 ? "눈을 마주보고 인사하기" : wish.title,
                    subtitle: selectedIndex == 0 ? "처음 만나서 반가워!" : wish.thought,
                    done: selectedIndex == 0 ? greetingCompletedSteps >= 1 : completed, unit: unit)
                if selectedIndex == 0 {
                    WishlistTaskRow(
                        title: "사진 찍기", subtitle: "이 순간을 사진으로 찍고싶어!\n오래오래 기억해야지",
                        done: greetingCompletedSteps >= 2, unit: unit)
                    WishlistTaskRow(
                        title: "이름 불러주기", subtitle: "내 이름은 양파카야\n지구인 이름은 뭐야?",
                        done: greetingCompletedSteps >= 3, unit: unit)
                }
            }
            WishlistRewardCard(number: selectedIndex + 1, completed: completed, unit: unit)
        }
        .backgroundPreferenceValue(WishlistMilestoneAnchors.self) { anchors in
            GeometryReader { geometry in
                let centers = anchors.map { geometry[$0] }.map { CGPoint(x: $0.midX, y: $0.midY) }
                    .sorted { $0.y < $1.y }
                Path { path in
                    if let first = centers.first, let last = centers.last {
                        path.move(to: first)
                        path.addLine(to: last)
                    }
                }
                .stroke(
                    Color(red: 1, green: 0.66, blue: 0.45),
                    style: StrokeStyle(lineWidth: unit, dash: [7 * unit, 7 * unit]))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
#Preview("첫번째 진행 목록") {
    WishlistProgressList(selectedIndex: 0, wish: WarpWish.all[0], completed: false, greetingCompletedSteps: 0)
        .padding().foregroundStyle(WishlistStyle.ink)
}

#Preview("두번째 진행 목록") {
    WishlistProgressList(selectedIndex: 1, wish: WarpWish.all[1], completed: false, greetingCompletedSteps: 0)
        .padding().foregroundStyle(WishlistStyle.ink)
}
