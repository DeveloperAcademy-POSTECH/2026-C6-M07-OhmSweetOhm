import SwiftUI

/// Supplied cloud artwork with one three-line text block.
struct LatestMemoryBubbleView: View {
    let memory: Memory
    /// Card width, shared by text measurement and layout.
    let width: CGFloat
    let onSelectMemory: (Memory) -> Void
    private var lineSpacing: CGFloat { width * 0.015 }
    private var textWidth: CGFloat { width * 0.76 }
    private var font: UIFont { .systemFont(ofSize: width * 0.045, weight: .bold) }

    /// Saved content only: the longest whole-sentence summary that fits three lines.
    private func note(_ memory: Memory) -> String {
        var display = memory
        display.note = memory.observationDiary ?? ""
        let candidates = display.bubbleCandidates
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
            onSelectMemory(memory)
        } label: {
            HomeSpeechBubbleLayout(title: "양파카의 관찰일지", message: note(memory))
                .frame(width: width)

        }
        .buttonStyle(.plain)
        .accessibilityLabel("양파카의 관찰: \(note(memory))")
        .accessibilityHint("이 관찰 일지의 상세를 엽니다")
        .accessibilityIdentifier("homeBubble")
        .foregroundStyle(Palette.ink)
    }

}
