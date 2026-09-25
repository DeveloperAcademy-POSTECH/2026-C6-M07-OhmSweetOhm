import SwiftUI

struct OSOHomeLandmarkInfoView: View {
    let landmark: OSOHomeLandmark

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(landmark.name)
                .font(.headline)

            Text(landmark.description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, OSOHomeDesignTokens.overlayHorizontalPadding)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(
            cornerRadius: OSOHomeDesignTokens.overlayCornerRadius,
            style: .continuous
        ))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
    }
}
