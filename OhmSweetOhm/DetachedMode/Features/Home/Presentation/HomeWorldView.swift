import SwiftUI

/// World-space geometry stays independent of menus, bubbles and popup presentation.
struct HomeWorldView: View {
    static let worldShift: CGFloat = 150
    let memories: [Memory]
    let addedAt: Date?
    let detachedAt: Date?
    let isPlaying: Bool
    let showsCompletedMemory: Bool
    let background: HomeBackgroundStyle
    let onOpenCollection: () -> Void
    let onSelectMemory: (Memory) -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                let landscape = geo.size.width > geo.size.height
                let scale = landscape ? geo.size.height / 1000 : max(geo.size.width / 852, geo.size.height / 1846)
                let ox = landscape ? geo.size.width * 0.55 - 426 * scale : (geo.size.width - 852 * scale) / 2
                // The whole world (background, cabinet, character, orb) sits lower by `HomeWorldView.worldShift`.
                let stageOy = landscape ? geo.size.height * 0.88 - CharacterPlacement.homeGroundY * scale : (geo.size.height - 1846 * scale) / 2 + HomeWorldView.worldShift
                let oy = stageOy - (!landscape ? HomeWorldView.worldShift : 0)
                // Sky gap revealed above the lowered background: same flat orange as the image's top edge.
                background.sky
                Image(background.asset).resizable()
                    .frame(width: 852 * scale, height: 1846 * scale)
                    .position(x: ox + 426 * scale, y: oy + 923 * scale)
                    .accessibilityHidden(true)
                LinearGradient(colors: [.white.opacity(0.02), .clear, .clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
                Button(action: onOpenCollection) { Color.clear.contentShape(Rectangle()) }
                    .frame(width: background.cabinetFrame.width * scale, height: background.cabinetFrame.height * scale)
                    .position(x: ox + background.cabinetFrame.midX * scale, y: oy + background.cabinetFrame.midY * scale)
                    .accessibilityLabel("구슬 수납장으로 가기")
                    .accessibilityIdentifier("memoryCabinet")
                ForEach(Array(memories.prefix(6).enumerated()), id: \.element.id) { index, memory in
                    Button { onSelectMemory(memory) } label: { OrbView(memory: memory).frame(width: background.orbDiameter * scale, height: background.orbDiameter * scale) }
                        .position(x: ox + background.shelfCenter(index).x * scale, y: oy + background.shelfCenter(index).y * scale)
                        .accessibilityLabel("기억 구슬: \(memory.title)")
                }
                CharacterStageView(scale: scale, ox: ox, oy: stageOy + background.characterOffsetY * scale, memories: memories,
                                   addedAt: addedAt, detachedAt: detachedAt, isPlaying: isPlaying,
                                   showsCompletedMemory: showsCompletedMemory)
                if let memory = memories.max(by: { $0.date < $1.date }) {
                    Button { onSelectMemory(memory) } label: { Color.clear.contentShape(Ellipse()) }
                        .frame(width: 305.3 * scale, height: 333.9 * scale)
                        .position(x: ox + (CharacterPlacement.homeX + 216.5) * scale,
                                  y: stageOy + (CharacterPlacement.homeGroundY - 91.1) * scale)
                        .accessibilityLabel("최근 기억 구슬: \(memory.title)")
                        .accessibilityIdentifier("mainMemoryOrb")
                }
            }
        }
    }
}
