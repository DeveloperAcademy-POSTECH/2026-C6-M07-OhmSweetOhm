import SwiftUI

struct OSOHomeWorldView: View {
    let worldSize: CGSize
    let landmarks: [OSOHomeLandmark]
    let yampacaWorldPosition: OSONormalizedPoint
    let currentActivity: OSOHomeActivity
    let yampacaMovementDuration: Double
    let doorInteractionArea: OSONormalizedRect
    let onYampacaPositionChanged: (OSONormalizedPoint) -> Void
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

            yampacaCharacter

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

    @ViewBuilder
    private var yampacaCharacter: some View {
        let character = OSOHomeCharacterView(activity: currentActivity)
            .frame(
                width: OSOHomeDesignTokens.characterSize,
                height: OSOHomeDesignTokens.characterSize
            )
            .position(yampacaWorldPosition.rendered(in: worldSize))
            .animation(
                .easeInOut(duration: yampacaMovementDuration),
                value: yampacaWorldPosition
            )

#if DEBUG
        character.gesture(
            DragGesture(
                minimumDistance: 0,
                coordinateSpace: .named(OSOHomeCoordinateSpace.world)
            )
            .onChanged { gestureValue in
                onYampacaPositionChanged(
                    OSONormalizedPoint(
                        x: gestureValue.location.x / max(worldSize.width, 1),
                        y: gestureValue.location.y / max(worldSize.height, 1)
                    )
                )
            }
        )
#else
        character
#endif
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
