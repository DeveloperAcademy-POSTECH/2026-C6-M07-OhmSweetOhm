import SwiftUI

struct OSOHomeDirectionGuideView: View {
    let leftLandmark: OSOHomeLandmark?
    let rightLandmark: OSOHomeLandmark?

    var body: some View {
        HStack {
            if let leftLandmark {
                directionLabel(
                    title: "← \(leftLandmark.name)",
                    alignment: .leading
                )
            }

            Spacer(minLength: 24)

            if let rightLandmark {
                directionLabel(
                    title: "\(rightLandmark.name) →",
                    alignment: .trailing
                )
            }
        }
        .padding(.horizontal, OSOHomeDesignTokens.hudEdgePadding)
        .allowsHitTesting(false)
    }

    private func directionLabel(
        title: String,
        alignment: Alignment
    ) -> some View {
        Text(title)
            .font(.subheadline.bold())
            .foregroundStyle(.primary)
            .lineLimit(2)
            .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
            .frame(maxWidth: 150, alignment: alignment)
    }
}
