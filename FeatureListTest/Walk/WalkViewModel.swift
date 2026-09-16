import ActivityKit
import Combine
import Foundation
import MapKit
import UIKit
import UserNotifications

@MainActor
final class WalkViewModel: ObservableObject {
    @Published private(set) var phase: WalkPhase = .idle
    @Published private(set) var behavior: YangpacaBehavior = .following
    @Published private(set) var session: WalkSession?
    @Published private(set) var discovery: MockDiscovery?
    @Published private(set) var heartCount = 0
    @Published private(set) var reactionMessage: String?
    @Published private(set) var userCoordinate = WalkViewModel.initialUserCoordinate
    @Published private(set) var yangpacaCoordinate = WalkViewModel.initialYangpacaCoordinate
    @Published private(set) var discoveryCoordinate: CLLocationCoordinate2D?
    @Published private(set) var routeCoordinates: [CLLocationCoordinate2D] = []

    private let activityManager = WalkActivityManager()
    private var autonomyTask: Task<Void, Never>?
    private var movementTask: Task<Void, Never>?
    private var circlingAngle = 0.0

    var availableBehaviors: [YangpacaBehavior] {
        [
            .following,
            .goingAhead,
            .lookingBack,
            .waiting,
            .wandering,
            .circling,
            .discovering,
            .returning
        ]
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

        WalkFeedback.prepare()
        WalkDiscoveryNotification.schedule(after: Self.discoveryNotificationDelay)

        if let session {
            Task {
                await activityManager.start(
                    startedAt: session.startDate,
                    behavior: behavior,
                    distance: session.distance
                )
            }
        }

        startAutonomousBehaviorLoop()
    }

    func addMockDistance(_ meters: Double = 100) {
        guard phase == .walking, var currentSession = session else { return }
        currentSession.distance += meters
        session = currentSession
        syncLiveActivity()
    }

    func moveMockUser(_ direction: MockMoveDirection) {
        guard phase == .walking else { return }

        let step = 12.0
        switch direction {
        case .forward:
            userCoordinate = coordinate(from: userCoordinate, northMeters: step, eastMeters: 0)
        case .backward:
            userCoordinate = coordinate(from: userCoordinate, northMeters: -step, eastMeters: 0)
        case .left:
            userCoordinate = coordinate(from: userCoordinate, northMeters: 0, eastMeters: -step)
        case .right:
            userCoordinate = coordinate(from: userCoordinate, northMeters: 0, eastMeters: step)
        }

        routeCoordinates.append(userCoordinate)
        addMockDistance(step)

        if distance(from: userCoordinate, to: yangpacaCoordinate) > maximumBehaviorRadius {
            transition(to: .returning)
        } else {
            updateYangpacaCoordinate()
        }
    }

    func moveToNextAvailableBehavior() {
        guard phase == .walking, !availableBehaviors.isEmpty else { return }

        guard let currentIndex = availableBehaviors.firstIndex(of: behavior) else {
            transition(to: availableBehaviors[0])
            return
        }

        let nextIndex = availableBehaviors.index(after: currentIndex)
        let nextBehavior = nextIndex == availableBehaviors.endIndex
            ? availableBehaviors[0]
            : availableBehaviors[nextIndex]

        if nextBehavior == .discovering {
            triggerDiscovery()
        } else {
            transition(to: nextBehavior)
        }
    }

    func forceBehavior(_ newBehavior: YangpacaBehavior) {
        guard phase == .walking else { return }
        if newBehavior == .discovering {
            triggerDiscovery()
        } else {
            transition(to: newBehavior)
        }
    }

    func triggerDiscovery() {
        guard phase == .walking else { return }
        autonomyTask?.cancel()
        beginDiscovery()

        autonomyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.finishDiscoveryAndResume()
        }
    }

    func viewTogether() {
        guard phase == .discovered else { return }
        autonomyTask?.cancel()
        phase = .viewingTogether
        syncLiveActivity()
    }

    func sendHeart() {
        guard phase == .viewingTogether else { return }
        heartCount += 1
        behavior = .reacting
        reactionMessage = heartCount == 1
            ? "양파카가 하트를 받고 활짝 웃어요!"
            : "양파카가 더 가까이 다가와 기뻐해요!"
        syncLiveActivity()
    }

    func returnToWalk() {
        guard phase == .discovered || phase == .viewingTogether else { return }
        autonomyTask?.cancel()
        beginReturningToWalk()

        autonomyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            guard await self.pauseWhileWalking(seconds: 3) else { return }
            self.transition(to: .following, feedback: .reunion)
            await self.runAutonomousBehaviorLoop()
        }
    }

    func requestWalkEnd() {
        guard phase == .walking else { return }
        autonomyTask?.cancel()
        movementTask?.cancel()
        behavior = .waiting
        phase = .ending
        syncLiveActivity()
    }

    func continueWalking() {
        guard phase == .ending else { return }
        phase = .walking
        transition(to: .lookingBack)

        autonomyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            guard await self.pauseWhileWalking(seconds: 2) else { return }
            self.transition(to: .following)
            await self.runAutonomousBehaviorLoop()
        }
    }

    func finishWalk() {
        guard phase == .ending, var currentSession = session else { return }
        autonomyTask?.cancel()
        movementTask?.cancel()
        currentSession.endDate = Date()
        session = currentSession
        behavior = .reacting
        phase = .finished
        WalkFeedback.play(.reunion)
        WalkDiscoveryNotification.cancel()

        Task {
            await activityManager.end(
                startedAt: currentSession.startDate,
                distance: currentSession.distance
            )
        }
    }

    func resetPrototype() {
        autonomyTask?.cancel()
        movementTask?.cancel()
        WalkDiscoveryNotification.cancel()
        Task { await activityManager.endImmediately() }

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
            await self?.runAutonomousBehaviorLoop()
        }
    }

    private func runAutonomousBehaviorLoop() async {
        while !Task.isCancelled, phase == .walking {
            guard await pauseWhileWalking(seconds: 4) else { return }
            transition(to: .goingAhead, feedback: .separation)

            guard await pauseWhileWalking(seconds: 4) else { return }
            transition(to: .lookingBack)

            guard await pauseWhileWalking(seconds: 2.5) else { return }
            transition(to: .waiting)

            guard await pauseWhileWalking(seconds: 2.5) else { return }
            transition(to: .wandering)

            guard await pauseWhileWalking(seconds: 4) else { return }
            transition(to: .circling)

            guard await pauseWhileWalking(seconds: 3) else { return }
            beginDiscovery()
            await finishDiscoveryAndResume()
        }
    }

    private func finishDiscoveryAndResume() async {
        do {
            try await Task<Never, Never>.sleep(nanoseconds: 6_000_000_000)
        } catch {
            return
        }

        guard phase == .discovered else { return }
        beginReturningToWalk()

        guard await pauseWhileWalking(seconds: 3) else { return }
        transition(to: .following, feedback: .reunion)
    }

    private func pauseWhileWalking(seconds: Double) async -> Bool {
        do {
            try await Task<Never, Never>.sleep(
                nanoseconds: UInt64(seconds * 1_000_000_000)
            )
        } catch {
            return false
        }

        return !Task.isCancelled && phase == .walking
    }

    private func beginDiscovery() {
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
        WalkFeedback.play(.discovery)
        syncLiveActivity()
    }

    private func beginReturningToWalk() {
        discovery = nil
        discoveryCoordinate = nil
        reactionMessage = nil
        phase = .walking
        transition(to: .returning)
    }

    private func transition(
        to newBehavior: YangpacaBehavior,
        feedback: WalkFeedback.Kind? = nil
    ) {
        behavior = newBehavior
        updateYangpacaCoordinate()
        if let feedback {
            WalkFeedback.play(feedback)
        }
        syncLiveActivity()
    }

    private func syncLiveActivity() {
        guard let session else { return }
        let currentBehavior = behavior
        let distance = session.distance

        Task {
            await activityManager.update(
                startedAt: session.startDate,
                behavior: currentBehavior,
                distance: distance
            )
        }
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
                northMeters: aheadDistance - 2,
                eastMeters: 0
            )
        case .waiting:
            target = nil
        case .wandering:
            target = randomCoordinate(inside: wanderingRange)
        case .circling:
            circlingAngle += .pi / 3
            target = coordinate(
                from: userCoordinate,
                northMeters: cos(circlingAngle) * circlingRadius,
                eastMeters: sin(circlingAngle) * circlingRadius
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
                northMeters: 27,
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
        let boundedTarget = behavior == .discovering
            ? target
            : coordinateLimitedToBehaviorRadius(target)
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

    private let maximumBehaviorRadius = 30.0
    private let aheadDistance = 24.0
    private let wanderingRange = 12.0...26.0
    private let circlingRadius = 18.0

    private static let discoveryNotificationDelay = 20.0

    private static let initialUserCoordinate = CLLocationCoordinate2D(
        latitude: 36.0140,
        longitude: 129.3230
    )

    private static let initialYangpacaCoordinate = CLLocationCoordinate2D(
        latitude: 36.0139,
        longitude: 129.3231
    )
}

private enum WalkFeedback {
    enum Kind {
        case separation
        case discovery
        case reunion
    }

    static func prepare() {
        UIImpactFeedbackGenerator(style: .medium).prepare()
        UINotificationFeedbackGenerator().prepare()
    }

    static func play(_ kind: Kind) {
        switch kind {
        case .separation:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.8)
        case .discovery:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .reunion:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

private enum WalkDiscoveryNotification {
    static let identifier = "walk.discovery"

    static func schedule(after delay: TimeInterval) {
        cancel()

        Task {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else { return }

            let content = UNMutableNotificationContent()
            content.title = "양파카가 뭔가 발견했어요!"
            content.body = "산책 화면으로 돌아가 양파카를 확인해 보세요."
            content.sound = .default
            content.userInfo = ["destination": "walk"]

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, delay),
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

@MainActor
private final class WalkActivityManager {
    private var activity: Activity<WalkActivityAttributes>?

    func start(
        startedAt: Date,
        behavior: YangpacaBehavior,
        distance: Double
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        await endImmediately()

        do {
            activity = try Activity.request(
                attributes: WalkActivityAttributes(petName: "양파카"),
                content: content(
                    startedAt: startedAt,
                    behavior: behavior,
                    distance: distance
                ),
                pushType: nil
            )
        } catch {
            activity = nil
        }
    }

    func update(
        startedAt: Date,
        behavior: YangpacaBehavior,
        distance: Double
    ) async {
        guard let currentActivity = activity ?? Activity<WalkActivityAttributes>.activities.first else {
            return
        }

        activity = currentActivity
        await currentActivity.update(
            content(
                startedAt: startedAt,
                behavior: behavior,
                distance: distance
            )
        )
    }

    func end(startedAt: Date, distance: Double) async {
        let finalContent = ActivityContent(
            state: WalkActivityAttributes.ContentState(
                behaviorTitle: "산책 완료",
                message: "오늘도 같이 걸어서 즐거웠어요!",
                startedAt: startedAt,
                distance: distance,
                isDiscovering: false
            ),
            staleDate: nil,
            relevanceScore: 0
        )

        for currentActivity in Activity<WalkActivityAttributes>.activities {
            await currentActivity.end(finalContent, dismissalPolicy: .immediate)
        }
        activity = nil
    }

    func endImmediately() async {
        for currentActivity in Activity<WalkActivityAttributes>.activities {
            await currentActivity.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
    }

    private func content(
        startedAt: Date,
        behavior: YangpacaBehavior,
        distance: Double
    ) -> ActivityContent<WalkActivityAttributes.ContentState> {
        ActivityContent(
            state: WalkActivityAttributes.ContentState(
                behaviorTitle: behavior.title,
                message: behavior.message,
                startedAt: startedAt,
                distance: distance,
                isDiscovering: behavior == .discovering
            ),
            staleDate: nil,
            relevanceScore: behavior == .discovering ? 100 : 60
        )
    }
}
