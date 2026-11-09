import SwiftUI

/// What Yangpaca says in the home memory card.
enum HomeBubbleContent {
    /// Before today's Attach: the current wish (nil = every wish completed).
    case mission(WarpWish?)
    /// After today's Attach: the single latest memory.
    case memory(Memory?)
}

/// A quiet rounded speech bubble. Touching the character never changes its content.
struct LatestMemoryBubbleView: View {
    let content: HomeBubbleContent
    /// Card width, shared by text measurement and layout.
    let width: CGFloat
    let onSelectMemory: (Memory) -> Void
    let onSelectMission: () -> Void
    private static let padH: CGFloat = 18, padV: CGFloat = 16, lineSpacing: CGFloat = 3
    private static func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
    }
    private static let font = rounded(13, .semibold)
    private static let alien = "~!@#@!~@#####"

    /// Saved content only: the longest whole-sentence summary ("…다...") that fits the 2 lines remaining below the alien text.
    private func note(_ memory: Memory?) -> String {
        let candidates = memory?.bubbleCandidates ?? ["너와의 첫 기억을 기다리고 있어."]
        let textWidth = max(1, width - Self.padH * 2)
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
            // The same horizontal inset is used by sentence measurement above.
            Text(verbatim: displayText)
                .font(Font(Self.font))
                .lineSpacing(Self.lineSpacing)
                .lineLimit(3)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Self.padH).padding(.vertical, Self.padV)
            .frame(width: width)
            .background(.white.opacity(0.88), in: YangpacaSpeechBubble())
            .shadow(color: .brown.opacity(0.06), radius: 8, y: 3)
            .contentShape(YangpacaSpeechBubble())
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

private struct YangpacaSpeechBubble: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r: CGFloat = 22
        let x = rect.minX + rect.width * 0.36
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: x + 29, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: x + 7, y: rect.maxY + 15),
                          control: CGPoint(x: x + 20, y: rect.maxY + 11))
        path.addQuadCurve(to: CGPoint(x: x, y: rect.maxY), control: CGPoint(x: x + 1, y: rect.maxY + 8))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
