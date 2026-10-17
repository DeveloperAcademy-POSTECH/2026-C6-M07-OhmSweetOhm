import AVFoundation
import SwiftUI
import UIKit

struct OSOHomeWorldView: View {
    private let homeSheepScale: CGFloat = 2

    @State private var isSheepCloseUp = false
    @State private var isSheepWalking = false
    @State private var isSheepSinging = false
    @State private var isUserInteractionInProgress = false
    @State private var sheepRoamingOffset = CGSize.zero
    @State private var lastRoamingOffset = CGSize.zero
    @State private var sheepMovementDirection: CGFloat = 0
    @State private var roamingTask: Task<Void, Never>?
    @State private var interactionTask: Task<Void, Never>?
    @State private var singingTask: Task<Void, Never>?
    @State private var greetingAudioPlayer: AVAudioPlayer?
    @State private var singingAudioPlayer: AVAudioPlayer?
    @State private var hasPerformedWelcome = false
    @State private var hurtReactionRequestID = 0
    @State private var isHurtReacting = false
    @State private var hurtReactionTask: Task<Void, Never>?
    @State private var hurtSoundPlayer = OSOHomeHurtSoundPlayer()

    let worldSize: CGSize
    let viewportSize: CGSize
    let viewportOffsetX: CGFloat
    let sheepArea: OSONormalizedRect
    let doorInteractionArea: OSONormalizedRect
    let galleryDoorInteractionArea: OSONormalizedRect
    let onEnterARMode: () -> Void
    let onEnterGallery: () -> Void

    var body: some View {
        let sizeRatio = homeSheepScale / 3
        let sheepFrame = sheepArea.rendered(in: worldSize)
        let normalSheepFrame = scaledFrame(
            sheepFrame,
            by: homeSheepScale
        )
        let closeUpSize = CGSize(
            width: max(
                worldSize.height * 0.85 * sizeRatio,
                normalSheepFrame.width * 1.15
            ),
            height: max(
                worldSize.height * 1.25 * sizeRatio,
                normalSheepFrame.height * 1.15
            )
        )
        let baseRenderedSheepFrame = isSheepCloseUp
            ? CGRect(
                x: sheepFrame.midX - (closeUpSize.width / 2),
                y: sheepFrame.midY - (closeUpSize.height / 2),
                width: closeUpSize.width,
                height: closeUpSize.height
            )
            : normalSheepFrame
        let renderedSheepFrame = baseRenderedSheepFrame.offsetBy(
            dx: sheepRoamingOffset.width,
            dy: sheepRoamingOffset.height
        )
        let arDoorFrame = doorInteractionArea.rendered(in: worldSize)
        let galleryDoorFrame = galleryDoorInteractionArea.rendered(in: worldSize)

        ZStack(alignment: .topLeading) {
            Image("oso_home_world_background")
                .resizable()
                .interpolation(.high)
                .frame(width: worldSize.width, height: worldSize.height)
                .accessibilityHidden(true)

            ZStack {
                OSOSheepModelView(
                    isWalking: isSheepWalking,
                    isSinging: isSheepSinging,
                    singingAudioPlayer: singingAudioPlayer,
                    movementDirection: sheepMovementDirection,
                    hurtReactionRequestID: hurtReactionRequestID
                )
                    .allowsHitTesting(false)

                if isSheepSinging {
                    OSOHomeSingingOverlay()
                        .transition(
                            .scale(scale: 0.55, anchor: .bottom)
                                .combined(with: .opacity)
                        )
                        .allowsHitTesting(false)
                }
            }
                .frame(
                    width: renderedSheepFrame.width,
                    height: renderedSheepFrame.height
                )
                .contentShape(Ellipse())
                .position(
                    x: renderedSheepFrame.midX,
                    y: renderedSheepFrame.midY
                )
                .gesture(sheepTapGesture(size: renderedSheepFrame.size))
                .accessibilityLabel("양")
                .accessibilityHint(
                    isSheepCloseUp
                        ? "두 번 탭하면 원래 크기로 돌아갑니다."
                        : "두 번 탭하면 화면 가까이 다가옵니다."
                )
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(named: "머리 톡톡") {
                    reactToHeadPokes()
                }
                .zIndex(isSheepCloseUp ? 1 : 0)

            OSOHomeDoorInteractionView(
                title: "AR공간으로 이동",
                accessibilityLabel: "AR 공간으로 이동",
                accessibilityHint: "두 번 탭하면 카메라를 이용한 AR 화면을 엽니다.",
                action: onEnterARMode
            )
                .frame(
                    width: arDoorFrame.width,
                    height: arDoorFrame.height
                )
                .position(
                    x: arDoorFrame.midX + 15,
                    y: arDoorFrame.midY
                )

            OSOHomeDoorInteractionView(
                title: "갤러리로 이동",
                accessibilityLabel: "갤러리로 이동",
                accessibilityHint: "두 번 탭하면 갤러리 화면을 엽니다.",
                action: onEnterGallery
            )
                .frame(
                    width: galleryDoorFrame.width,
                    height: galleryDoorFrame.height
                )
                .position(
                    x: galleryDoorFrame.midX,
                    y: galleryDoorFrame.midY - 30
                )
        }
        .frame(width: worldSize.width, height: worldSize.height)
        .clipped()
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                beginWelcomeIfVisible()
            }
        }
        .onChange(of: viewportOffsetX) { _, _ in
            beginWelcomeIfVisible()
        }
        .onDisappear {
            roamingTask?.cancel()
            interactionTask?.cancel()
            singingTask?.cancel()
            hurtReactionTask?.cancel()
            hurtSoundPlayer.stop()
            isHurtReacting = false
            greetingAudioPlayer?.stop()
            singingAudioPlayer?.stop()
            hasPerformedWelcome = false
        }
    }

    private func sheepTapGesture(size: CGSize) -> AnyGesture<Void> {
        if isSheepCloseUp && !isSheepWalking {
            return AnyGesture(
                SpatialTapGesture(count: 2)
                    .exclusively(before: SpatialTapGesture(count: 1))
                    .onEnded { result in
                        switch result {
                        case .first(let tap):
                            if isHeadHit(tap.location, in: size) {
                                reactToHeadPokes()
                            } else {
                                handleSheepTap(worldHeight: worldSize.height)
                            }
                        case .second:
                            handleSheepTap(worldHeight: worldSize.height)
                        }
                    }
                    .map { _ in () }
            )
        }

        return AnyGesture(
            SpatialTapGesture(count: 1)
                .onEnded { _ in
                    handleSheepTap(worldHeight: worldSize.height)
                }
                .map { _ in () }
        )
    }

    private func isHeadHit(_ point: CGPoint, in size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let x = point.x / size.width
        let y = point.y / size.height
        return (0.15...0.85).contains(x) && (0.10...0.53).contains(y)
    }

    private func reactToHeadPokes() {
        guard !isHurtReacting else { return }
        roamingTask?.cancel()
        interactionTask?.cancel()
        hurtReactionTask?.cancel()
        stopWelcomePerformance()
        isUserInteractionInProgress = true
        isSheepWalking = false
        isSheepSinging = false
        isHurtReacting = true
        hurtReactionRequestID &+= 1
        hurtSoundPlayer.play()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)

        hurtReactionTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            isHurtReacting = false
            if isSheepCloseUp {
                returnSheepToWorld(worldHeight: worldSize.height)
            } else {
                isUserInteractionInProgress = false
                startRoaming(worldHeight: worldSize.height)
            }
        }
    }

    private func handleSheepTap(worldHeight: CGFloat) {
        guard !isHurtReacting else { return }
        guard !isUserInteractionInProgress || !isSheepWalking else { return }
        if isSheepCloseUp {
            returnSheepToWorld(worldHeight: worldHeight)
            return
        }

        roamingTask?.cancel()
        interactionTask?.cancel()
        stopWelcomePerformance()
        playGreetingSound()
        OSOTestEventStore.shared.record("interaction_call", outcome: "home_greeting")
        isUserInteractionInProgress = true
        lastRoamingOffset = sheepRoamingOffset
        isSheepWalking = true
        sheepMovementDirection = 0

        let sheepFrame = sheepArea.rendered(
            in: CGSize(width: worldSize.width, height: worldHeight)
        )
        let normalSheepFrame = scaledFrame(sheepFrame, by: homeSheepScale)
        let closeUpHalfWidth = max(
            worldHeight * 0.425,
            normalSheepFrame.width * 0.575
        )
        let currentCenterX = sheepFrame.midX + sheepRoamingOffset.width
        let closeUpCenterX = min(
            max(currentCenterX, closeUpHalfWidth),
            worldSize.width - closeUpHalfWidth
        )
        let closeUpVerticalMargin = worldHeight * 0.44
        let requestedCenterY = sheepFrame.midY
            + lastRoamingOffset.height
            + (worldHeight * 0.055)
        let closeUpCenterY = min(
            max(requestedCenterY, closeUpVerticalMargin),
            worldHeight - closeUpVerticalMargin
        )
        withAnimation(.easeInOut(duration: 1.8)) {
            isSheepCloseUp = true
            sheepRoamingOffset = CGSize(
                width: closeUpCenterX - sheepFrame.midX,
                height: closeUpCenterY - sheepFrame.midY
            )
        }

        interactionTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            isSheepWalking = false

            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            returnSheepToWorld(worldHeight: worldHeight)
        }
    }

    private func returnSheepToWorld(worldHeight: CGFloat) {
        interactionTask?.cancel()
        isSheepWalking = true
        sheepMovementDirection = 0
        withAnimation(.easeInOut(duration: 1.5)) {
            isSheepCloseUp = false
            sheepRoamingOffset = lastRoamingOffset
        }

        interactionTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            isSheepWalking = false
            isUserInteractionInProgress = false
            startRoaming(worldHeight: worldHeight)
        }
    }

    private func startRoaming(worldHeight: CGFloat) {
        guard !isUserInteractionInProgress else { return }
        roamingTask?.cancel()
        roamingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))

            while !Task.isCancelled, !isUserInteractionInProgress {
                let sheepFrame = scaledFrame(
                    sheepArea.rendered(
                        in: CGSize(width: worldSize.width, height: worldHeight)
                    ),
                    by: homeSheepScale
                )
                let horizontalMargin = max(
                    sheepFrame.width * 0.52,
                    worldHeight * 0.12
                )
                let currentCenterX = sheepFrame.midX + sheepRoamingOffset.width
                let minimumTravel = worldSize.width * 0.36
                let leftRange = horizontalMargin...(max(
                    horizontalMargin,
                    currentCenterX - minimumTravel
                ))
                let rightRange = min(
                    worldSize.width - horizontalMargin,
                    currentCenterX + minimumTravel
                )...(worldSize.width - horizontalMargin)
                let canMoveLeft = leftRange.upperBound > leftRange.lowerBound
                let canMoveRight = rightRange.upperBound > rightRange.lowerBound
                let targetCenterX: CGFloat
                if canMoveLeft, canMoveRight {
                    targetCenterX = Bool.random()
                        ? CGFloat.random(in: leftRange)
                        : CGFloat.random(in: rightRange)
                } else if canMoveLeft {
                    targetCenterX = CGFloat.random(in: leftRange)
                } else if canMoveRight {
                    targetCenterX = CGFloat.random(in: rightRange)
                } else {
                    targetCenterX = min(
                        max(currentCenterX, horizontalMargin),
                        worldSize.width - horizontalMargin
                    )
                }
                let targetCenterY = CGFloat.random(
                    in: safeCenterYRange(
                        for: sheepFrame,
                        worldHeight: worldHeight
                    )
                )
                let target = CGSize(
                    width: targetCenterX - sheepFrame.midX,
                    height: targetCenterY - sheepFrame.midY
                )
                let horizontalDistance = target.width - sheepRoamingOffset.width
                sheepMovementDirection = horizontalDistance == 0
                    ? 0
                    : (horizontalDistance > 0 ? 1 : -1)
                isSheepWalking = true

                let distance = hypot(
                    target.width - sheepRoamingOffset.width,
                    target.height - sheepRoamingOffset.height
                )
                let duration = min(
                    9.5,
                    max(3.8, Double(distance / worldHeight) * 3.9)
                )
                withAnimation(.linear(duration: duration)) {
                    sheepRoamingOffset = target
                    lastRoamingOffset = target
                }

                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled, !isUserInteractionInProgress else { return }
                isSheepWalking = false
                sheepMovementDirection = 0

                try? await Task.sleep(
                    for: .seconds(Double.random(in: 1.2...2.4))
                )
            }
        }
    }

    private func scaledFrame(_ frame: CGRect, by scale: CGFloat) -> CGRect {
        CGRect(
            x: frame.midX - (frame.width * scale / 2),
            y: frame.midY - (frame.height * scale / 2),
            width: frame.width * scale,
            height: frame.height * scale
        )
    }

    private func safeCenterYRange(
        for sheepFrame: CGRect,
        worldHeight: CGFloat
    ) -> ClosedRange<CGFloat> {
        let visualVerticalMargin = min(
            worldHeight * 0.44,
            max(worldHeight * 0.18, sheepFrame.height * 0.36)
        )
        let lowerBound = max(
            visualVerticalMargin,
            worldHeight * OSOHomeDesignTokens.walkableFloorCenterYRange.lowerBound
        )
        let upperBound = min(
            worldHeight - visualVerticalMargin,
            worldHeight * OSOHomeDesignTokens.walkableFloorCenterYRange.upperBound
        )

        guard lowerBound <= upperBound else {
            let center = worldHeight * 0.54
            return center...center
        }
        return lowerBound...upperBound
    }

    private func playGreetingSound() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)

            if greetingAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaGreeting",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                greetingAudioPlayer = try AVAudioPlayer(contentsOf: url)
                greetingAudioPlayer?.prepareToPlay()
            }
            greetingAudioPlayer?.currentTime = 0
            greetingAudioPlayer?.play()
        } catch {
#if DEBUG
            print("홈 양파카 반김 효과음을 재생하지 못했습니다: \(error)")
#endif
        }
    }

    private func startWelcomePerformance(worldHeight: CGFloat) {
        roamingTask?.cancel()
        singingTask?.cancel()
        isSheepWalking = false
        isSheepSinging = true
        playWelcomeSong()

        singingTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(8.3))
            guard !Task.isCancelled else { return }
            isSheepSinging = false
            startRoaming(worldHeight: worldHeight)
        }
    }

    private func beginWelcomeIfVisible() {
        guard !hasPerformedWelcome else { return }

        let baseFrame = scaledFrame(
            sheepArea.rendered(in: worldSize),
            by: homeSheepScale
        )
        let sheepFrame = baseFrame.offsetBy(
            dx: sheepRoamingOffset.width,
            dy: sheepRoamingOffset.height
        )
        let viewport = CGRect(
            x: viewportOffsetX,
            y: 0,
            width: viewportSize.width,
            height: viewportSize.height
        )
        let detectionArea = viewport.insetBy(
            dx: -(viewport.width * 0.08),
            dy: -(viewport.height * 0.08)
        )
        guard detectionArea.contains(
            CGPoint(x: sheepFrame.midX, y: sheepFrame.midY)
        ) else { return }

        hasPerformedWelcome = true
        startWelcomePerformance(worldHeight: worldSize.height)
    }

    private func stopWelcomePerformance() {
        singingTask?.cancel()
        singingTask = nil
        isSheepSinging = false
        singingAudioPlayer?.stop()
    }

    private func playWelcomeSong() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)

            if singingAudioPlayer == nil {
                guard let url = Bundle.main.url(
                    forResource: "YampacaWelcomeSong",
                    withExtension: "wav"
                ) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                singingAudioPlayer = try AVAudioPlayer(contentsOf: url)
                singingAudioPlayer?.volume = 0.66
                singingAudioPlayer?.numberOfLoops = 1
                singingAudioPlayer?.isMeteringEnabled = true
                singingAudioPlayer?.prepareToPlay()
            }
            singingAudioPlayer?.currentTime = 0
            singingAudioPlayer?.play()
        } catch {
#if DEBUG
            print("홈 양파카 노래를 재생하지 못했습니다: \(error)")
#endif
        }
    }
}
