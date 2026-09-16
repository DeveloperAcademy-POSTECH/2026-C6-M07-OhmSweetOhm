import Combine
import Foundation
import MapKit

@MainActor
final class WalkViewModel: ObservableObject {
    @Published private(set) var phase: WalkPhase = .idle
    @Published private(set) var behavior: YangpacaBehavior = .following
    @Published var intimacyLevel: IntimacyLevel = .level1 {
        didSet {
            applyIntimacyRuleIfNeeded()
        }
    }
    @Published private(set) var session: WalkSession?
    @Published private(set) var discovery: MockDiscovery?
    @Published private(set) var heartCount = 0
    @Published private(set) var reactionMessage: String?
    @Published private(set) var userCoordinate = CLLocationCoordinate2D(
        latitude: 36.0140,
        longitude: 129.3230
    )
    @Published private(set) var yangpacaCoordinate = CLLocationCoordinate2D(
        latitude: 36.0139,
        longitude: 129.3231
    )
    @Published private(set) var discoveryCoordinate: CLLocationCoordinate2D?
    @Published private(set) var routeCoordinates: [CLLocationCoordinate2D] = []

    private var autonomyTask: Task<Void, Never>?
    private var movementTask: Task<Void, Never>?
    private var circlingAngle = 0.0

    var availableBehaviors: [YangpacaBehavior] {
        intimacyLevel.availableBehaviors
    }

    func startWalk() {
        autonomyTask?.cancel()
        movementTask?.cancel()

        session = WalkSession(startDate: Date(), endDate: nil, distance: 0)
        discovery = nil
        discoveryCoordinate = nil
        heartCount = 0
        reactionMessage = nil
        userCoordinate = Self.initialUserCoordinate
        routeCoordinates = [Self.initialUserCoordinate]
        circlingAngle = 0
        behavior = .following
        updateYangpacaCoordinate(immediately: true)
        phase = .walking
        startAutonomousBehaviorLoop()
    }

    func addMockDistance(_ meters: Double = 100) {
        guard phase == .walking, var currentSession = session else { return }
        currentSession.distance += meters
        session = currentSession
    }

    func moveMockUser(_ direction: MockMoveDirection) {
        guard phase == .walking else { return }

        let step = 12.0
        switch direction {
        case .forward:
            userCoordinate = coordinate(
                from: userCoordinate,
                northMeters: step,
                eastMeters: 0
            )
        case .backward:
            userCoordinate = coordinate(
                from: userCoordinate,
                northMeters: -step,
                eastMeters: 0
            )
        case .left:
            userCoordinate = coordinate(
                from: userCoordinate,
                northMeters: 0,
                eastMeters: -step
            )
        case .right:
            userCoordinate = coordinate(
                from: userCoordinate,
                northMeters: 0,
                eastMeters: step
            )
        }

        routeCoordinates.append(userCoordinate)
        addMockDistance(step)

        if distance(from: userCoordinate, to: yangpacaCoordinate) > maximumBehaviorRadius {
            behavior = availableBehaviors.contains(.returning) ? .returning : .following
        }

        updateYangpacaCoordinate()
    }

    func moveToNextAvailableBehavior() {
        guard phase == .walking, !availableBehaviors.isEmpty else { return }

        if let currentIndex = availableBehaviors.firstIndex(of: behavior) {
            let nextIndex = availableBehaviors.index(after: currentIndex)
            behavior = nextIndex == availableBehaviors.endIndex
                ? availableBehaviors[0]
                : availableBehaviors[nextIndex]
        } else {
            behavior = availableBehaviors[0]
        }

        updateYangpacaCoordinate()
    }

    func forceBehavior(_ newBehavior: YangpacaBehavior) {
        behavior = newBehavior
        updateYangpacaCoordinate()
    }

    func triggerDiscovery() {
        guard phase == .walking else { return }
        discovery = .sample
        discoveryCoordinate = coordinate(
            from: userCoordinate,
            northMeters: 22,
            eastMeters: 12
        )
        heartCount = 0
        reactionMessage = nil
        behavior = .discovering
        updateYangpacaCoordinate()
        phase = .discovered
    }

    func viewTogether() {
        guard phase == .discovered else { return }
        phase = .viewingTogether
    }

    func sendHeart() {
        guard phase == .viewingTogether else { return }
        heartCount += 1
        behavior = .reacting
        reactionMessage = heartCount == 1
            ? "양파카가 하트를 받고 활짝 웃어요!"
            : "양파카가 더 가까이 다가와 기뻐해요!"
    }

    func returnToWalk() {
        guard phase == .discovered || phase == .viewingTogether else { return }
        discovery = nil
        discoveryCoordinate = nil
        reactionMessage = nil
        behavior = .following
        updateYangpacaCoordinate()
        phase = .walking
    }

    func requestWalkEnd() {
        guard phase == .walking else { return }
        movementTask?.cancel()
        behavior = .waiting
        phase = .ending
    }

    func continueWalking() {
        guard phase == .ending else { return }
        behavior = availableBehaviors.contains(.lookingBack) ? .lookingBack : .following
        updateYangpacaCoordinate()
        phase = .walking
    }

    func finishWalk() {
        guard phase == .ending, var currentSession = session else { return }
        autonomyTask?.cancel()
        movementTask?.cancel()
        currentSession.endDate = Date()
        session = currentSession
        behavior = .reacting
        phase = .finished
    }

    func resetPrototype() {
        autonomyTask?.cancel()
        movementTask?.cancel()
        phase = .idle
        behavior = .following
        session = nil
        discovery = nil
        discoveryCoordinate = nil
        userCoordinate = Self.initialUserCoordinate
        yangpacaCoordinate = Self.initialYangpacaCoordinate
        routeCoordinates = []
        heartCount = 0
        reactionMessage = nil
        circlingAngle = 0
    }

    private func startAutonomousBehaviorLoop() {
        autonomyTask?.cancel()
        autonomyTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task<Never, Never>.sleep(nanoseconds: 4_000_000_000)
                } catch {
                    return
                }

                guard let self else { return }
                self.performAutonomousBehaviorStep()
            }
        }
    }

    private func performAutonomousBehaviorStep() {
        guard phase == .walking else { return }

        if distance(from: userCoordinate, to: yangpacaCoordinate) > maximumBehaviorRadius {
            behavior = availableBehaviors.contains(.returning) ? .returning : .following
            updateYangpacaCoordinate()
            return
        }

        var candidates = availableBehaviors.filter {
            $0 != .discovering && $0 != .reacting
        }

        if candidates.count > 1 {
            candidates.removeAll { $0 == behavior }
        }

        behavior = candidates.randomElement() ?? .following
        updateYangpacaCoordinate()
    }

    private func applyIntimacyRuleIfNeeded() {
        guard phase == .walking else { return }

        if !availableBehaviors.contains(behavior) {
            behavior = .following
        } else if distance(from: userCoordinate, to: yangpacaCoordinate) > maximumBehaviorRadius {
            behavior = availableBehaviors.contains(.returning) ? .returning : .following
        }

        updateYangpacaCoordinate()
    }

    private func updateYangpacaCoordinate(immediately: Bool = false) {
        let target: CLLocationCoordinate2D?

        switch behavior {
        case .following:
            target = coordinate(
                from: userCoordinate,
                northMeters: -Double.random(in: 6...10),
                eastMeters: Double.random(in: -3...3)
            )
        case .goingAhead:
            target = coordinate(
                from: userCoordinate,
                northMeters: aheadDistance,
                eastMeters: Double.random(in: -4...4)
            )
        case .lookingBack:
            target = coordinate(
                from: userCoordinate,
                northMeters: min(maximumBehaviorRadius, aheadDistance - 2),
                eastMeters: 0
            )
        case .waiting:
            target = nil
        case .wandering:
            target = randomCoordinate(inside: wanderingRange)
        case .circling:
            circlingAngle += .pi / 3
            let radius = min(maximumBehaviorRadius, circlingRadius)
            target = coordinate(
                from: userCoordinate,
                northMeters: cos(circlingAngle) * radius,
                eastMeters: sin(circlingAngle) * radius
            )
        case .returning:
            target = coordinate(
                from: userCoordinate,
                northMeters: -6,
                eastMeters: 3
            )
        case .discovering:
            guard let discoveryCoordinate else { return }
            target = coordinate(
                from: discoveryCoordinate,
                northMeters: -3,
                eastMeters: -2
            )
        case .suggesting:
            target = coordinate(
                from: userCoordinate,
                northMeters: min(maximumBehaviorRadius, 27),
                eastMeters: 8
            )
        case .reacting:
            target = coordinate(
                from: userCoordinate,
                northMeters: -4,
                eastMeters: 2
            )
        }

        guard let target else { return }
        let boundedTarget = behavior == .discovering ? target : coordinateLimitedToBehaviorRadius(target)
        moveYangpaca(to: boundedTarget, immediately: immediately)
    }

    private func moveYangpaca(to target: CLLocationCoordinate2D, immediately: Bool) {
        movementTask?.cancel()

        guard !immediately else {
            yangpacaCoordinate = target
            return
        }

        let start = yangpacaCoordinate
        movementTask = Task { @MainActor [weak self] in
            let stepCount = 12

            for step in 1...stepCount {
                do {
                    try await Task<Never, Never>.sleep(nanoseconds: 140_000_000)
                } catch {
                    return
                }

                guard let self else { return }
                let linearProgress = Double(step) / Double(stepCount)
                let easedProgress = linearProgress * linearProgress * (3 - 2 * linearProgress)
                self.yangpacaCoordinate = self.interpolatedCoordinate(
                    from: start,
                    to: target,
                    progress: easedProgress
                )
            }
        }
    }

    private func randomCoordinate(inside range: ClosedRange<Double>) -> CLLocationCoordinate2D {
        let radius = Double.random(in: range)
        let angle = Double.random(in: 0..<(2 * .pi))
        return coordinate(
            from: userCoordinate,
            northMeters: cos(angle) * radius,
            eastMeters: sin(angle) * radius
        )
    }

    private func coordinateLimitedToBehaviorRadius(
        _ target: CLLocationCoordinate2D
    ) -> CLLocationCoordinate2D {
        let targetDistance = distance(from: userCoordinate, to: target)
        guard targetDistance > maximumBehaviorRadius else { return target }

        return interpolatedCoordinate(
            from: userCoordinate,
            to: target,
            progress: maximumBehaviorRadius / targetDistance
        )
    }

    private func interpolatedCoordinate(
        from start: CLLocationCoordinate2D,
        to end: CLLocationCoordinate2D,
        progress: Double
    ) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: start.latitude + (end.latitude - start.latitude) * progress,
            longitude: start.longitude + (end.longitude - start.longitude) * progress
        )
    }

    private func coordinate(
        from origin: CLLocationCoordinate2D,
        northMeters: Double,
        eastMeters: Double
    ) -> CLLocationCoordinate2D {
        let latitudeDelta = northMeters / 111_111
        let longitudeMetersPerDegree = 111_111 * cos(origin.latitude * .pi / 180)
        let longitudeDelta = eastMeters / longitudeMetersPerDegree

        return CLLocationCoordinate2D(
            latitude: origin.latitude + latitudeDelta,
            longitude: origin.longitude + longitudeDelta
        )
    }

    private func distance(
        from start: CLLocationCoordinate2D,
        to end: CLLocationCoordinate2D
    ) -> CLLocationDistance {
        MKMapPoint(start).distance(to: MKMapPoint(end))
    }

    private var maximumBehaviorRadius: Double {
        switch intimacyLevel {
        case .level1: 10
        case .level2: 18
        case .level3: 25
        case .level4: 30
        }
    }

    private var aheadDistance: Double {
        switch intimacyLevel {
        case .level1: 8
        case .level2: 15
        case .level3: 22
        case .level4: 28
        }
    }

    private var wanderingRange: ClosedRange<Double> {
        switch intimacyLevel {
        case .level1: 5...9
        case .level2: 8...17
        case .level3: 10...24
        case .level4: 12...30
        }
    }

    private var circlingRadius: Double {
        switch intimacyLevel {
        case .level1: 8
        case .level2: 14
        case .level3: 20
        case .level4: 26
        }
    }

    private static let initialUserCoordinate = CLLocationCoordinate2D(
        latitude: 36.0140,
        longitude: 129.3230
    )

    private static let initialYangpacaCoordinate = CLLocationCoordinate2D(
        latitude: 36.0139,
        longitude: 129.3231
    )
}
