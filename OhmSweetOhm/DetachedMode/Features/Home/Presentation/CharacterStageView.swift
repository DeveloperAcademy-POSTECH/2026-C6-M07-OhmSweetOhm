import SwiftUI

/// One supplied home GIF; the glass stays behind its stroking paws.
struct CharacterStageView: View {
    let scale: CGFloat
    let ox: CGFloat
    let oy: CGFloat
    let memories: [Memory]
    let isPlaying: Bool
    let showsCompletedMemory: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let animationLayout = CharacterAnimationLayout()
        let unit = CharacterAnimationLayout.stageUnit
        let groundY = oy + CharacterPlacement.homeGroundY * scale
        let side = 640 * unit * scale
        let centerY = groundY - (600.0 - 320) * unit * scale
        let photo = Memory.latestCreated(in: memories).flatMap { MemoryPhotoStorage.image(for: $0) }
        ZStack {
            Ellipse().fill(.brown.opacity(0.20))
                .frame(width: 210 * unit * scale, height: 26 * unit * scale).blur(radius: 5)
                .position(x: ox + CharacterPlacement.homeX * scale, y: groundY)
                .allowsHitTesting(false)
            MainMemoryOrbView(photo: photo, showsPhoto: showsCompletedMemory, isPlaying: isPlaying)
                .frame(width: CharacterPlacement.orbWidth * scale, height: CharacterPlacement.orbHeight * scale)
                .position(x: ox + (CharacterPlacement.homeX + CharacterPlacement.orbOffsetX) * scale + CharacterPlacement.orbHorizontalOffset,
                          y: oy + (CharacterPlacement.homeGroundY + CharacterPlacement.orbOffsetY) * scale + CharacterPlacement.orbVerticalOffset)
                .allowsHitTesting(false)
            CharacterGIFView(reduceMotion: reduceMotion, isPlaying: isPlaying)
                .scaleEffect(animationLayout.scale, anchor: UnitPoint(x: 0.5, y: 600.0 / 640))
                .offset(y: animationLayout.verticalOffset * unit * scale)
                .frame(width: side, height: side)
                .position(x: ox + CharacterPlacement.homeX * scale, y: centerY)
                .allowsHitTesting(false)
            Button {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            } label: { Color.clear.contentShape(Rectangle()) }
                .frame(width: 310 * unit * scale, height: 420 * unit * scale)
                .position(x: ox + CharacterPlacement.homeX * scale, y: groundY - 210 * unit * scale)
                .accessibilityLabel("양파카 터치")
                .accessibilityIdentifier("characterTouch")
        }
    }
}
