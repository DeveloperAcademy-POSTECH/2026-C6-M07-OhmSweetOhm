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
    private static let alien = "~!@#@!~@#####"

    /// Saved content only: the longest whole-sentence summary ("…다...") that fits the 2 lines remaining below the alien text.
    private func note(_ memory: Memory?) -> String {
        let candidates = memory?.bubbleCandidates ?? ["너와의 첫 기억을 기다리고 있어."]
        let textWidth = max(1, self.textWidth)
        let style = NSMutableParagraphStyle(); style.lineSpacing = Self.lineSpacing
        let limit = Self.font.lineHeight * 2 + Self.lineSpacing + 1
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

    // One Text owns the line limit, so the alien prefix is part of the 3-line budget.
    private var displayText: String {
        switch content {
        case .memory(let memory): Self.alien + "\n" + note(memory)
        case .mission(let wish): Self.alien + "\n" + (wish?.title ?? "새로운 모험을 함께 찾아보기") + "\n" + (wish?.invitation ?? "너와 함께라면 다음 모험도 즐거울 것 같아!")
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

