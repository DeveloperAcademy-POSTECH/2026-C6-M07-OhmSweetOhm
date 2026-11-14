import SwiftUI

/// Supplied cloud artwork with one three-line text block.
struct LatestMemoryBubbleView: View {
    let memory: Memory?
    /// Card width, shared by text measurement and layout.
    let width: CGFloat
    let onSelectMemory: (Memory) -> Void
    private var lineSpacing: CGFloat { width * 0.005 }
    private var textWidth: CGFloat { width * 0.78 }
    private static func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
    }
    private var font: UIFont { UIFont(name: "BMJUA", size: width * 0.045) ?? Self.rounded(width * 0.045, .semibold) }

    /// Saved content only: the longest whole-sentence summary that fits three lines.
    private func note(_ memory: Memory?) -> String {
        var display = memory
        if let memory, memory.sessionData != nil, memory.observationDiary == nil {
            return memory.diaryError == nil ? "양파카가 관찰 일지를 쓰고 있어요." : "보관한 이야기로 일지를 다시 만들 수 있어요."
        }
        if let memory { display?.note = memory.cardDiary ?? memory.observationDiary ?? memory.note }
        let candidates = display?.bubbleCandidates ?? ["너와의 첫 기억을 기다리고 있어."]
        let textWidth = max(1, self.textWidth)
        let style = NSMutableParagraphStyle(); style.lineSpacing = lineSpacing
        let limit = font.lineHeight * 3 + lineSpacing * 2 + 1
        return candidates.first { text in
            (text as NSString).boundingRect(with: CGSize(width: textWidth, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                                            attributes: [.font: font, .paragraphStyle: style], context: nil).height <= limit
        } ?? candidates.last ?? ""
    }

    var body: some View {
        Button {
            if let memory { onSelectMemory(memory) }
        } label: {
            HomeSpeechBubbleLayout(title: "양파카의 혼잣말", message: note(memory))
                .frame(width: width)

        }
        .buttonStyle(.plain).disabled(memory == nil)
        .accessibilityLabel(memory.map { "양파카의 관찰: \(note($0))" } ?? "너와의 첫 기억을 기다리고 있어")
        .accessibilityHint(memory == nil ? "" : "이 관찰 일지의 상세를 엽니다")
        .accessibilityIdentifier("homeBubble")
        .foregroundStyle(Palette.ink)
    }

}
