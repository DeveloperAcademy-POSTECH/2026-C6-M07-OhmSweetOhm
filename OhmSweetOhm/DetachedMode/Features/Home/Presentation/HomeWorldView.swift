import SwiftUI

/// World-space geometry stays independent of menus, bubbles and popup presentation.
struct HomeWorldView: View {
    static let worldShift: CGFloat = 368
    let memories: [Memory]
    let favoriteMemories: [Memory]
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
                // Character and main orb share a scaled offset from the background artwork.
                let stageOy = landscape ? geo.size.height * 0.88 - CharacterPlacement.homeGroundY * scale : (geo.size.height - 1846 * scale) / 2 + HomeWorldView.worldShift * scale
                let oy = stageOy - (!landscape ? HomeWorldView.worldShift * scale : 0)
                // Fill any area outside the background artwork.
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
                Text("최애 구슬")
                    .font(.jua(size: 28 * scale)).foregroundStyle(Color(red: 1, green: 0.56, blue: 0.25))
                    .position(x: ox + 219 * scale - 4, y: oy + 1098 * scale + 1)
                    .accessibilityHidden(true)
                ForEach(0..<4, id: \.self) { index in
                    if index < favoriteMemories.count {
                        let memory = favoriteMemories[index]
                        Button { onSelectMemory(memory) } label: {
                            MainMemoryOrbView(photo: MemoryPhotoStorage.image(for: memory), showsPhoto: true, isPlaying: false)
                        }
                        .frame(width: 100 * scale, height: 107 * scale)
                        .position(x: ox + background.shelfCenter(index).x * scale, y: oy + background.shelfCenter(index).y * scale)
                        .accessibilityLabel("최애 구슬: \(memory.title)")
                        .accessibilityIdentifier("favoriteMemoryOrb-\(index)")
                    } else {
                        MainMemoryOrbView(photo: nil, showsPhoto: false, isPlaying: false)
                            .frame(width: 100 * scale, height: 107 * scale)
                            .position(x: ox + background.shelfCenter(index).x * scale, y: oy + background.shelfCenter(index).y * scale)
                            .allowsHitTesting(false)
                    }
                }
                CharacterStageView(scale: scale, ox: ox, oy: stageOy + background.characterOffsetY * scale, memories: memories,
                                   addedAt: addedAt, detachedAt: detachedAt, isPlaying: isPlaying,
                                   showsCompletedMemory: showsCompletedMemory)
                if let memory = memories.max(by: { $0.date < $1.date }) {
                    Button { onSelectMemory(memory) } label: { Color.clear.contentShape(Ellipse()) }
                        .frame(width: CharacterPlacement.orbWidth * scale, height: CharacterPlacement.orbHeight * scale)
                        .position(x: ox + (CharacterPlacement.homeX + CharacterPlacement.orbOffsetX) * scale,
                                  y: stageOy + (CharacterPlacement.homeGroundY + CharacterPlacement.orbOffsetY) * scale)
                        .accessibilityLabel("최근 기억 구슬: \(memory.title)")
                        .accessibilityIdentifier("mainMemoryOrb")
                }
            }
        }
    }
}
