import CoreGraphics
import Combine
import Foundation

@MainActor
final class OSOHomeViewModel: ObservableObject {
    @Published private(set) var yampacaWorldPosition: OSONormalizedPoint
    @Published private(set) var isDirectionGuideEnabled = false
    @Published var isARModePresented = false
    @Published private(set) var visibleWorldRange: ClosedRange<CGFloat> = 0...1
    @Published private(set) var currentActivity: OSOHomeActivity = .eating
    @Published private(set) var isYampacaTravelling = false

    let backgroundImageAspectRatio: CGFloat = 5236.0 / 1748.0
    let doorInteractionArea = OSONormalizedRect(
        x: 0.858,
        y: 0.10,
        width: 0.125,
        height: 0.60
    )
    let landmarks: [OSOHomeLandmark]
    let yampacaMovementDuration: Double = 3.8

    private var autonomousHomeLifeTask: Task<Void, Never>?

    init(
        yampacaWorldPosition: OSONormalizedPoint? = nil,
        landmarks: [OSOHomeLandmark]? = nil
    ) {
        self.yampacaWorldPosition = yampacaWorldPosition ?? .init(x: 0.10, y: 0.60)
        self.landmarks = landmarks ?? OSOHomeViewModel.defaultLandmarks
    }

    var nearbyLandmark: OSOHomeLandmark? {
        nearbyLandmark(for: yampacaWorldPosition)
    }

    var nearestLeftLandmark: OSOHomeLandmark? {
        landmarks
            .filter { direction(of: $0) == .left }
            .max { firstLandmark, secondLandmark in
                firstLandmark.normalizedPosition.x < secondLandmark.normalizedPosition.x
            }
    }

    var nearestRightLandmark: OSOHomeLandmark? {
        landmarks
            .filter { direction(of: $0) == .right }
            .min { firstLandmark, secondLandmark in
                firstLandmark.normalizedPosition.x < secondLandmark.normalizedPosition.x
            }
    }

    func homeWorldContentWidth(
        for homeWorldHeight: CGFloat,
        minimumWidth: CGFloat
    ) -> CGFloat {
        max(homeWorldHeight * backgroundImageAspectRatio, minimumWidth)
    }

    func nearbyLandmark(
        for yampacaPosition: OSONormalizedPoint
    ) -> OSOHomeLandmark? {
        landmarks
            .map { landmark in
                (
                    landmark: landmark,
                    distance: OSOHomeWorldGeometry.distance(
                        from: yampacaPosition,
                        to: landmark.normalizedPosition
                    )
                )
            }
            .filter { $0.distance <= $0.landmark.proximityRadius }
            .min { $0.distance < $1.distance }?
            .landmark
    }

    func direction(of landmark: OSOHomeLandmark) -> OSOHomeLandmarkDirection {
        OSOHomeWorldGeometry.direction(
            of: landmark,
            visibleWorldRange: visibleWorldRange
        )
    }

    func updateVisibleWorldRange(
        scrollOffset: CGFloat,
        viewportWidth: CGFloat,
        homeWorldContentWidth: CGFloat
    ) {
        guard homeWorldContentWidth > 0 else {
            visibleWorldRange = 0...1
            return
        }

        let maximumOffset = max(homeWorldContentWidth - viewportWidth, 0)
        let clampedOffset = min(max(scrollOffset, 0), maximumOffset)
        let lowerBound = min(max(clampedOffset / homeWorldContentWidth, 0), 1)
        let upperBound = min(
            max((clampedOffset + viewportWidth) / homeWorldContentWidth, lowerBound),
            1
        )
        visibleWorldRange = lowerBound...upperBound
    }

    func updateYampacaPosition(_ position: OSONormalizedPoint) {
        yampacaWorldPosition = position
    }

    func startAutonomousHomeLife() {
        guard autonomousHomeLifeTask == nil else { return }

        autonomousHomeLifeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            do {
                try await Task.sleep(for: .seconds(2.5))
            } catch {
                return
            }

            while !Task.isCancelled {
                let visibleLandmarks = self.landmarks.filter {
                    self.visibleWorldRange.contains($0.normalizedPosition.x)
                }
                let destinationCandidates = visibleLandmarks.filter {
                    OSOHomeWorldGeometry.distance(
                        from: self.yampacaWorldPosition,
                        to: $0.normalizedPosition
                    ) > 0.04
                }

                guard let destination = (
                    destinationCandidates.isEmpty
                        ? visibleLandmarks
                        : destinationCandidates
                ).randomElement() else {
                    try? await Task.sleep(for: .seconds(1))
                    continue
                }

                self.isYampacaTravelling = true
                self.currentActivity = .walking
                self.yampacaWorldPosition = destination.normalizedPosition

                do {
                    try await Task.sleep(for: .seconds(self.yampacaMovementDuration))
                } catch {
                    return
                }

                self.isYampacaTravelling = false
                self.currentActivity = destination.activity

                do {
                    try await Task.sleep(for: .seconds(Double.random(in: 4.5...7.5)))
                } catch {
                    return
                }
            }
        }
    }

    func stopAutonomousHomeLife() {
        autonomousHomeLifeTask?.cancel()
        autonomousHomeLifeTask = nil
    }

    func toggleDirectionGuide() {
        isDirectionGuideEnabled.toggle()
    }

    func enterARMode() {
        isARModePresented = true
    }
}

private extension OSOHomeViewModel {
    static let defaultLandmarks: [OSOHomeLandmark] = [
        OSOHomeLandmark(
            id: "feeding",
            name: "밥먹기",
            description: "양파카의 밥과 물을 챙겨줄 수 있어요.",
            normalizedPosition: .init(x: 0.10, y: 0.60),
            proximityRadius: 0.055,
            activity: .eating
        ),
        OSOHomeLandmark(
            id: "bath",
            name: "샤워하기",
            description: "양파카를 깨끗하게 씻겨줄 수 있어요.",
            normalizedPosition: .init(x: 0.14, y: 0.62),
            proximityRadius: 0.055,
            activity: .showering
        ),
        OSOHomeLandmark(
            id: "height",
            name: "키재기",
            description: "벽의 눈금에서 양파카의 키를 확인해요.",
            normalizedPosition: .init(x: 0.29, y: 0.47),
            proximityRadius: 0.055,
            activity: .measuringHeight
        ),
        OSOHomeLandmark(
            id: "sleep",
            name: "잠자기",
            description: "포근한 침대에서 양파카가 쉬는 곳이에요.",
            normalizedPosition: .init(x: 0.43, y: 0.58),
            proximityRadius: 0.065,
            activity: .sleeping
        ),
        OSOHomeLandmark(
            id: "stretch",
            name: "아무데서나 목 늘리기",
            description: "방 안 어디서나 양파카가 목을 길게 늘려요.",
            normalizedPosition: .init(x: 0.22, y: 0.80),
            proximityRadius: 0.07,
            activity: .stretching
        ),
        OSOHomeLandmark(
            id: "snack",
            name: "간식 찾기",
            description: "상자 근처에서 양파카의 간식을 찾아봐요.",
            normalizedPosition: .init(x: 0.55, y: 0.61),
            proximityRadius: 0.06,
            activity: .findingSnack
        ),
        OSOHomeLandmark(
            id: "workshop",
            name: "공방에서 도예하기",
            description: "공방에서 양파카와 도예 활동을 할 수 있어요.",
            normalizedPosition: .init(x: 0.71, y: 0.43),
            proximityRadius: 0.07,
            activity: .makingPottery
        ),
        OSOHomeLandmark(
            id: "display",
            name: "도예 작품 자랑하기",
            description: "완성한 도예 작품을 선반에 전시해요.",
            normalizedPosition: .init(x: 0.77, y: 0.28),
            proximityRadius: 0.06,
            activity: .displayingPottery
        ),
        OSOHomeLandmark(
            id: "toy",
            name: "장난감 가지고 놀기",
            description: "양파카가 좋아하는 장난감으로 놀아줘요.",
            normalizedPosition: .init(x: 0.67, y: 0.80),
            proximityRadius: 0.07,
            activity: .playing
        ),
        OSOHomeLandmark(
            id: "grass",
            name: "풀 쌓아두기",
            description: "양파카를 위한 풀을 보관하는 곳이에요.",
            normalizedPosition: .init(x: 0.81, y: 0.61),
            proximityRadius: 0.06,
            activity: .stackingGrass
        )
    ]
}
