import SwiftUI

struct OSOHomeWorldView: View {
    let worldSize: CGSize
    let landmarks: [OSOHomeLandmark]
    let doorInteractionArea: OSONormalizedRect
    let onEnterARMode: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("oso_home_world_background")
                .resizable()
                .interpolation(.high)
                .frame(width: worldSize.width, height: worldSize.height)
                .accessibilityHidden(true)

            ForEach(landmarks) { landmark in
                OSOHomeLandmarkAnchorView(landmark: landmark)
                    .position(landmark.normalizedPosition.rendered(in: worldSize))
            }

            OSOHomeDoorInteractionView(onEnterARMode: onEnterARMode)
                .frame(
                    width: doorInteractionArea.rendered(in: worldSize).width,
                    height: doorInteractionArea.rendered(in: worldSize).height
                )
                .position(
                    x: doorInteractionArea.rendered(in: worldSize).midX,
                    y: doorInteractionArea.rendered(in: worldSize).midY
                )
        }
        .frame(width: worldSize.width, height: worldSize.height)
        .coordinateSpace(name: OSOHomeCoordinateSpace.world)
        .clipped()
    }
}

private struct OSOHomeLandmarkAnchorView: View {
    let landmark: OSOHomeLandmark

    var body: some View {
        Color.clear
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(landmark.name)
            .accessibilityValue(landmark.description)
    }
}

enum OSOHomeCoordinateSpace {
    static let world = "oso.home.world"
    static let scrollViewport = "oso.home.scroll.viewport"
}
