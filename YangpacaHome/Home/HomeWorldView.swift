import SwiftUI

/// World-space geometry stays independent of menus, bubbles and popup presentation.
struct HomeWorldView: View {
    static let worldShift: CGFloat = 96
    let memories: [Memory]
    let addedAt: Date?
    let detachedAt: Date?
    let isPlaying: Bool
    let onOpenCollection: () -> Void
    let onSelectMemory: (Memory) -> Void
    private func shelfCenter(_ index: Int) -> CGPoint {
        CGPoint(x: 85 + (index % 3) * 106, y: index < 3 ? 859 : 982)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                let landscape = geo.size.width > geo.size.height
                let scale = landscape ? geo.size.height / 1000 : max(geo.size.width / 852, geo.size.height / 1846)
                let ox = landscape ? geo.size.width * 0.55 - 426 * scale : (geo.size.width - 852 * scale) / 2
                // The whole world (background, cabinet, character, orb) sits lower by `HomeWorldView.worldShift`.
                let oy = landscape ? geo.size.height * 0.88 - CharacterPlacement.homeGroundY * scale : (geo.size.height - 1846 * scale) / 2 + HomeWorldView.worldShift
                // Sky gap revealed above the lowered background: same flat orange as the image's top edge.
                Color(red: 253 / 255, green: 154 / 255, blue: 78 / 255)
                Image("HomeBackground").resizable()
                    .frame(width: 852 * scale, height: 1846 * scale)
                    .position(x: ox + 426 * scale, y: oy + 923 * scale)
                    .accessibilityHidden(true)
                LinearGradient(colors: [.white.opacity(0.02), .clear, .clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
                Button(action: onOpenCollection) { Color.clear.contentShape(Rectangle()) }
                    .frame(width: 365 * scale, height: 290 * scale)
                    .position(x: ox + 190 * scale, y: oy + 915 * scale)
                    .accessibilityLabel("구슬 수납장으로 가기")
                    .accessibilityIdentifier("memoryCabinet")
                ForEach(Array(memories.prefix(6).enumerated()), id: \.element.id) { index, memory in
                    Button { onSelectMemory(memory) } label: { OrbView(memory: memory).frame(width: 106 * scale, height: 106 * scale) }
                        .position(x: ox + shelfCenter(index).x * scale, y: oy + shelfCenter(index).y * scale)
                        .accessibilityLabel("기억 구슬: \(memory.title)")
                }
                CharacterStageView(scale: scale, ox: ox, oy: oy, memories: memories,
                                   addedAt: addedAt, detachedAt: detachedAt, isPlaying: isPlaying)
            }
        }
    }
}
