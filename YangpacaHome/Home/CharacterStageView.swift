import SwiftUI

/// Only this subtree observes the 10 Hz character movement updates.
struct CharacterStageView: View {
    let scale: CGFloat
    let ox: CGFloat
    let oy: CGFloat
    let memories: [Memory]
    let addedAt: Date?
    let detachedAt: Date?
    let isPlaying: Bool
    @StateObject private var behavior = CharacterBehaviorController()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        characterStage(scale: scale, ox: ox, oy: oy)
            .task(id: isPlaying) {
                updateBehavior()
                guard isPlaying else { return }
                while !Task.isCancelled {
                    let travelling = behavior.action == .walking || behavior.action == .returning
                    do { try await Task.sleep(for: .seconds(travelling ? 0.1 : 0.25)) }
                    catch { return }
                    updateBehavior()
                }
            }
            .onChange(of: addedAt) { _, _ in updateBehavior() }
            .onChange(of: detachedAt) { _, _ in updateBehavior() }
            .onAppear {
                #if DEBUG
                if let value = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--behavior-preview=") })?.split(separator: "=").last,
                   let action = CharacterBehavior(rawValue: String(value)) { behavior.preview(action) }
                #endif
            }
    }

    private func updateBehavior() {
        behavior.tick(now: Date(), addedAt: addedAt, detachedAt: detachedAt, visible: isPlaying)
    }
    private var recentMemory: Memory? {
        memories.filter { !$0.isExample && (0..<7200).contains(Date().timeIntervalSince($0.addedAt ?? $0.date)) }
            .max { ($0.addedAt ?? $0.date) < ($1.addedAt ?? $1.date) }
    }
    private var behaviorPhotoMemory: Memory? {
        if let recent = recentMemory { return recent }
        #if DEBUG
        if behavior.isPreviewing { return memories.first(where: { MemoryPhotoStorage.image(for: $0) != nil }) }
        #endif
        return nil
    }
    private func characterStage(scale: CGFloat, ox: CGFloat, oy: CGFloat) -> some View {
        let placement = CharacterPlacement(actorX: behavior.actorX)
        let animationLayout = CharacterAnimationLayout(resource: behavior.action.resource)
        let unit = 530.0 / 480
        let groundY = oy + placement.groundY * scale
        let side = 640 * unit * scale
        let centerY = groundY - (600.0 - 320) * unit * scale
        let photo = behaviorPhotoMemory.flatMap { MemoryPhotoStorage.image(for: $0) }
        // A permanent world object, drawn IN FRONT of the actor at the home spot.
        // Fitted to the idle/murmur clips: the paw rests on the sphere and the clips'
        // prop-cut edges stay hidden behind the glass (canvas sphere (515, 485), r 108).
        let orbWorldX = CharacterPlacement.homeX + 216.5
        let orbWorldY = CharacterPlacement.homeGroundY - 91.1
        return ZStack {
            Ellipse().fill(.brown.opacity(0.20))
                .frame(width: 210 * unit * placement.scale * scale, height: 26 * unit * placement.scale * scale).blur(radius: 5)
                .position(x: ox + placement.x * scale, y: groundY).allowsHitTesting(false)
            ZStack {
                CharacterGIFView(action: behavior.action, reduceMotion: reduceMotion, isPlaying: isPlaying)
                    .scaleEffect(animationLayout.scale, anchor: UnitPoint(x: 0.5, y: 600.0 / 640))
                    .offset(y: animationLayout.verticalOffset * unit * scale)
                    .scaleEffect(x: behavior.action == .returning ? -1 : 1, y: 1)
                    .id(behavior.playbackID).transition(.opacity)
            }
            .frame(width: side, height: side)
            .scaleEffect(placement.scale, anchor: UnitPoint(x: 0.5, y: 600.0 / 640))
            .position(x: ox + placement.x * scale, y: centerY)
            .allowsHitTesting(false)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: behavior.playbackID)
            MainMemoryOrbView(photo: photo, showsPhoto: behavior.action == .photo)
                .frame(width: 305.3 * scale, height: 333.9 * scale)
                .position(x: ox + orbWorldX * scale, y: oy + orbWorldY * scale)
                .allowsHitTesting(false)
            Button {
                behavior.touch()
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            } label: { Color.clear.contentShape(Rectangle()) }
                .frame(width: 310 * unit * placement.scale * scale, height: 420 * unit * placement.scale * scale)
                .position(x: ox + placement.x * scale, y: groundY - 210 * unit * placement.scale * scale)
                .accessibilityLabel("양파카 터치, 가볍게 기지개 켜기")
                .accessibilityIdentifier("characterTouch")
        }
        .animation(reduceMotion ? nil : .linear(duration: 0.12), value: behavior.actorX)
    }
}
