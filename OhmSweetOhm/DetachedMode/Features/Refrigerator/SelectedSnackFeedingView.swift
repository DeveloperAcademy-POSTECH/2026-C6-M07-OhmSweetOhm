import SwiftUI

/// One selected memory, presented as a PNG that can be carried to Yangpaca.
struct SelectedFeedingSnack: View {
    let seed: Seed
    var onFeed: () -> Void
    var onDrop: (CGPoint) -> Bool
    var imageSize: CGFloat = 84
    var minimumPressDuration: Double = 0
    @GestureState private var dragOffset: CGSize = .zero

    var body: some View {
        Image(seed.snack.assetName)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: imageSize, height: imageSize)
            .contentShape(Rectangle())
            .offset(dragOffset)
            .gesture(LongPressGesture(minimumDuration: minimumPressDuration)
                .sequenced(before: DragGesture(minimumDistance: 4, coordinateSpace: .named("selected-feeding-stage")))
                .updating($dragOffset) { value, offset, _ in
                    if case let .second(true, drag?) = value { offset = drag.translation }
                }
                .onEnded { value in
                    if case let .second(true, drag?) = value { _ = onDrop(drag.location) }
                })
            .accessibilityLabel("양파카에게 줄 \(seed.snack.title)")
            .accessibilityHint("양파카에게 끌어다 주세요")
            .accessibilityAction(named: "양파카에게 주기", onFeed)
            .accessibilityIdentifier("selected-feeding-snack")
    }
}

/// Matches HomeCharacterView's drop region after its 46pt top / 20pt side padding.
nonisolated enum SelectedSnackDropArea {
    static func rect(in stage: CGSize) -> CGRect {
        let width = max(0, stage.width - 40)
        let height = max(0, stage.height - 46)
        return CGRect(x: 20 + width * 0.19, y: 46 + height * 0.15,
                      width: width * 0.62, height: height * 0.80)
    }
}

struct SelectedSnackFeedingTray: View {
    let seed: Seed?
    var onBrowse: () -> Void
    var onFeed: () -> Void
    var onDrop: (CGPoint) -> Bool

    var body: some View {
        VStack(spacing: 16) {
            Group {
                if let seed {
                    VStack(spacing: 2) {
                        SelectedFeedingSnack(seed: seed, onFeed: onFeed, onDrop: onDrop)
                            .zIndex(1)
                        Text(seed.occurredAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits)))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Colors.Text.disabled, in: Capsule())
                    }
                    .frame(width: 112, height: 124)
                    .background(Colors.hintBackground, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("선택한 간식: \(seed.snack.title), \(seed.occurredAt.formatted(date: .abbreviated, time: .omitted))에 생성")
                    .accessibilityAction(named: "양파카에게 주기", onFeed)
                } else {
                    Text("함께한 기억을 떠올리고 있어요")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Colors.Text.secondary)
                        .frame(height: 124)
                }
            }

            Button(action: onBrowse) {
                Text("간식 냉장고 보기")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Colors.Text.onColor)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Colors.Orange.main, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("selected-snack-open-archive")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .accessibilityIdentifier("selected-snack-feeding-tray")
    }
}
