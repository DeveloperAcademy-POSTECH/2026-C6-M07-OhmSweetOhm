import SwiftUI

struct OSOHomeWorldView: View {
    @State private var isSheepCloseUp = false
    @State private var isSheepWalking = false
    @State private var isUserInteractionInProgress = false
    @State private var sheepRoamingOffset = CGSize.zero
    @State private var lastRoamingOffset = CGSize.zero
    @State private var sheepMovementDirection: CGFloat = 0
    @State private var roamingTask: Task<Void, Never>?
    @State private var interactionTask: Task<Void, Never>?

    let worldSize: CGSize
    let sheepArea: OSONormalizedRect
    let doorInteractionArea: OSONormalizedRect
    let galleryDoorInteractionArea: OSONormalizedRect
    let onEnterARMode: () -> Void
    let onEnterGallery: () -> Void

    var body: some View {
        let sheepFrame = sheepArea.rendered(in: worldSize)
        let closeUpSize = CGSize(
            width: worldSize.height * 0.85,
            height: worldSize.height * 1.25
        )
        let baseRenderedSheepFrame = isSheepCloseUp
            ? CGRect(
                x: sheepFrame.midX - (closeUpSize.width / 2),
                y: sheepFrame.midY - (closeUpSize.height / 2),
                width: closeUpSize.width,
                height: closeUpSize.height
            )
            : sheepFrame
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
                    movementDirection: sheepMovementDirection
                )
                    .allowsHitTesting(false)
            }
                .frame(
                    width: renderedSheepFrame.width,
                    height: renderedSheepFrame.height
                )
                .contentShape(Rectangle())
                .position(
                    x: renderedSheepFrame.midX,
                    y: renderedSheepFrame.midY
                )
                .onTapGesture {
                    handleSheepTap(worldHeight: worldSize.height)
                }
                .accessibilityLabel("양")
                .accessibilityHint(
                    isSheepCloseUp
                        ? "두 번 탭하면 원래 크기로 돌아갑니다."
                        : "두 번 탭하면 화면 가까이 다가옵니다."
                )
                .accessibilityAddTraits(.isButton)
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
            startRoaming(worldHeight: worldSize.height)
        }
        .onDisappear {
            roamingTask?.cancel()
            interactionTask?.cancel()
        }
    }

    private func handleSheepTap(worldHeight: CGFloat) {
        if isSheepCloseUp {
            returnSheepToWorld(worldHeight: worldHeight)
            return
        }

        roamingTask?.cancel()
        interactionTask?.cancel()
        isUserInteractionInProgress = true
        lastRoamingOffset = sheepRoamingOffset
        isSheepWalking = true
        sheepMovementDirection = 0

        let sheepFrame = sheepArea.rendered(
            in: CGSize(width: worldSize.width, height: worldHeight)
        )
        let closeUpHalfWidth = worldHeight * 0.425
        let currentCenterX = sheepFrame.midX + sheepRoamingOffset.width
        let closeUpCenterX = min(
            max(currentCenterX, closeUpHalfWidth),
            worldSize.width - closeUpHalfWidth
        )
        withAnimation(.easeInOut(duration: 1.8)) {
            isSheepCloseUp = true
            sheepRoamingOffset = CGSize(
                width: closeUpCenterX - sheepFrame.midX,
                height: lastRoamingOffset.height + (worldHeight * 0.055)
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
                let sheepFrame = sheepArea.rendered(
                    in: CGSize(width: worldSize.width, height: worldHeight)
                )
                let horizontalMargin = max(
                    sheepFrame.width * 0.52,
                    worldHeight * 0.12
                )
                let currentCenterX = sheepFrame.midX + sheepRoamingOffset.width
                let minimumTravel = worldSize.width * 0.25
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
                    targetCenterX = worldSize.width - currentCenterX
                }
                let targetCenterY = CGFloat.random(
                    in: (worldHeight * 0.40)...(worldHeight * 0.69)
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
                    12.0,
                    max(4.5, Double(distance / worldHeight) * 4.8)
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
}
