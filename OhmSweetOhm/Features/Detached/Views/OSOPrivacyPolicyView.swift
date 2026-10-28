import SwiftUI

/// Offline policy text shared with the document prepared for publication.
struct OSOPrivacyPolicyView: View {
    private enum Block {
        case title(String)
        case heading(String)
        case paragraph(String)
        case bullet(String)
        case purpose(information: String, use: String)
    }

    private let blocks: [Block] = {
        guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "md"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            return [.title("개인정보처리방침"),
                    .paragraph("방침을 불러오지 못했습니다. [oso.mypet@gmail.com](mailto:oso.mypet@gmail.com)으로 문의해 주세요.")]
        }
        var result: [Block] = []
        for paragraph in source.components(separatedBy: "\n\n") {
            let text = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if text.hasPrefix("# ") {
                result.append(.title(String(text.dropFirst(2))))
            } else if text.hasPrefix("## ") {
                result.append(.heading(String(text.dropFirst(3))))
            } else if text.hasPrefix("| ") {
                // Stack each information/purpose pair so the table remains
                // readable on narrow screens and at large Dynamic Type sizes.
                for line in text.components(separatedBy: "\n").dropFirst(2) {
                    let cells = line.split(separator: "|").map {
                        $0.trimmingCharacters(in: .whitespaces)
                    }
                    if cells.count == 2 {
                        result.append(.purpose(information: cells[0], use: cells[1]))
                    }
                }
            } else if text.hasPrefix("- ") {
                for line in text.components(separatedBy: "\n") {
                    result.append(.bullet(String(line.dropFirst(2))))
                }
            } else {
                result.append(.paragraph(text))
            }
        }
        return result
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .title(let text):
                    Text(text)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                case .heading(let text):
                    Text(text)
                        .font(.headline)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                case .paragraph(let text):
                    policyText(text)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").accessibilityHidden(true)
                        policyText(text)
                    }
                case .purpose(let information, let use):
                    VStack(alignment: .leading, spacing: 6) {
                        Text(information).fontWeight(.semibold)
                        Text("이용 목적: \(use)")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .font(.subheadline)
        .lineSpacing(5)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("privacy-policy-content")
    }

    private func policyText(_ text: String) -> Text {
        Text((try? AttributedString(markdown: text)) ?? AttributedString(text))
    }
}
