import SwiftUI

/// What Yangpaca says in the home memory card.
enum HomeBubbleContent {
    /// Before today's Attach: the current wish (nil = every wish completed).
    case mission(WarpWish?)
    /// After today's Attach: the single latest memory.
    case memory(Memory?)
}

/// Supplied cloud artwork with one three-line text block.
struct LatestMemoryBubbleView: View {
    let content: HomeBubbleContent
    /// Card width, shared by text measurement and layout.
    let width: CGFloat
    let onSelectMemory: (Memory) -> Void
    let onSelectMission: () -> Void
    private static let lineSpacing: CGFloat = 3
    private var textWidth: CGFloat { width * 0.78 }
    private static func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
    }
    private static let font = UIFont(name: "BMJUA", size: 15) ?? rounded(15, .semibold)

    /// Saved content only: the longest whole-sentence summary that fits three lines.
    private func note(_ memory: Memory?) -> String {
        var display = memory
        if let memory, memory.sessionData != nil, memory.observationDiary == nil {
            return memory.diaryError == nil ? "양파카가 관찰 일지를 쓰고 있어요." : "보관한 이야기로 일지를 다시 만들 수 있어요."
        }
        if let memory { display?.note = memory.cardDiary ?? memory.observationDiary ?? memory.note }
        let candidates = display?.bubbleCandidates ?? ["너와의 첫 기억을 기다리고 있어."]
        let textWidth = max(1, self.textWidth)
        let style = NSMutableParagraphStyle(); style.lineSpacing = Self.lineSpacing
        let limit = Self.font.lineHeight * 3 + Self.lineSpacing * 2 + 1
        return candidates.first { text in
            (text as NSString).boundingRect(with: CGSize(width: textWidth, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                                            attributes: [.font: Self.font, .paragraphStyle: style], context: nil).height <= limit
        } ?? candidates.last ?? ""
    }

    var body: some View {
        Button(action: select) {
            let height = width * 552 / 1384
            ZStack(alignment: .topLeading) {
                Image("CabinetSpeech").resizable().scaledToFit()
                    .frame(width: width, height: height)
                    .accessibilityHidden(true)
                Text(verbatim: displayText)
                    .font(Font(Self.font))
                    .lineSpacing(Self.lineSpacing)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .frame(width: textWidth, height: height * 0.70, alignment: .leading)
                    .position(x: width * 0.49, y: height * 0.42)
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(isEmptyMemory)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(hint)
        .accessibilityIdentifier("homeBubble")
        .foregroundStyle(Palette.ink)
    }

    // Keep the saved content within the shared three-line budget.
    private var displayText: String {
        switch content {
        case .memory(let memory): note(memory)
        case .mission(let wish): (wish?.title ?? "새로운 모험을 함께 찾아보기") + "\n" + (wish?.invitation ?? "너와 함께라면 다음 모험도 즐거울 것 같아!")
        }
    }

    private var isEmptyMemory: Bool { if case .memory(nil) = content { true } else { false } }
    private func select() {
        switch content {
        case .mission: onSelectMission()
        case .memory(let memory): if let memory { onSelectMemory(memory) }
        }
    }
    private var accessibilityText: String {
        switch content {
        case .mission(let wish): "지구에 가면 해보고 싶은 것: \(wish?.title ?? "새로운 모험을 함께 찾아보기")"
        case .memory(let memory): memory.map { "가장 최신 기억: \($0.note)" } ?? "너와의 첫 기억을 기다리고 있어"
        }
    }
    private var hint: String {
        switch content {
        case .mission: "위시리스트를 엽니다"
        case .memory(let memory): memory == nil ? "" : "이 기억의 상세를 엽니다"
        }
    }
}

