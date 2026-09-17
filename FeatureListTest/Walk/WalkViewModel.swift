import ActivityKit
import AVFoundation
import Combine
import CoreLocation
import Foundation
import MapKit
import UIKit
import UserNotifications

enum WalkLocationState: Equatable {
    case idle
    case requesting
    case active
    case denied
    case unavailable

    var title: String {
        switch self {
        case .idle: "GPS 대기"
        case .requesting: "GPS 찾는 중"
        case .active: "실제 GPS 기록 중"
        case .denied: "위치 권한 필요"
        case .unavailable: "GPS 사용 불가"
        }
    }

    var systemImage: String {
        switch self {
        case .idle: "location"
        case .requesting: "location.circle"
        case .active: "location.fill"
        case .denied: "location.slash.fill"
        case .unavailable: "exclamationmark.triangle.fill"
        }
    }
}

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
    @Published private(set) var locationState: WalkLocationState = .idle
    @Published private(set) var reactionEvents: [WalkReactionEvent] = []
    @Published private(set) var didChooseExtraWalk = false
    @Published private(set) var isMockMovementEnabled = false

    private let activityManager = WalkActivityManager()
    private let locationService = WalkLocationService()
    private var timelineTask: Task<Void, Never>?
    private var movementTask: Task<Void, Never>?
    private var discoveryReturnTask: Task<Void, Never>?
    private var circlingAngle = 0.0
    private var lastAcceptedLocation: CLLocation?
    private var lastMeaningfulMovementDate: Date?
    private var hasMeaningfulMovement = false
    private var extraWalkUntil: Date?
    private var lastLiveActivityUpdate = Date.distantPast

    var availableBehaviors: [YangpacaBehavior] {
        [.following, .goingAhead, .lookingBack, .waiting, .wandering, .circling, .discovering, .returning]
    }

    var respondedReactionCount: Int {
        reactionEvents.filter(\.didRespond).count
    }

    var presentedReactionCount: Int {
        reactionEvents.count
    }

    var currentReaction: WalkReactionKind? {
        if phase == .discovered || phase == .viewingTogether {
            return .discovery
        }

        switch behavior {
        case .goingAhead, .lookingBack:
            return .goingAhead
        case .waiting:
            return .waiting
        default:
            return reactionEvents.last(where: { !$0.didRespond })?.kind
        }
    }

    init() {
        locationService.onStateChange = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                self.locationState = state
                if state == .denied || state == .unavailable {
                    self.isMockMovementEnabled = true
                }
            }
        }

        locationService.onLocation = { [weak self] location in
            Task { @MainActor in
                self?.receive(location)
            }
        }

        restoreActiveWalkIfNeeded()
    }

    func startWalk() {
        cancelRuntimeTasks()
        locationService.stop()

        let now = Date()
        session = WalkSession(startDate: now, endDate: nil, distance: 0)
        discovery = nil
        discoveryCoordinate = nil
        heartCount = 0
        reactionMessage = nil
        reactionEvents = []
        didChooseExtraWalk = false
        extraWalkUntil = nil
        lastAcceptedLocation = nil
        lastMeaningfulMovementDate = now
        hasMeaningfulMovement = false
        isMockMovementEnabled = false
        userCoordinate = Self.initialUserCoordinate
        routeCoordinates = [Self.initialUserCoordinate]
        circlingAngle = 0
        behavior = .following
        updateYangpacaCoordinate(immediately: true)
        phase = .walking

        WalkFeedback.prepare()
        WalkReactionNotification.schedule(
            aheadAfter: Self.aheadReactionTime,
            discoveryAfter: Self.discoveryReactionTime
        )
        locationService.start()

        if let session {
            Task {
                await activityManager.start(
                    startedAt: session.startDate,
                    behavior: behavior,
                    distance: session.distance,
                    separationDistance: distance(from: userCoordinate, to: yangpacaCoordinate),
                    reactionEvents: reactionEvents,
                    activeReaction: currentReaction
                )
            }
        }

        persistActiveWalk()
        startTestTimeline()
    }

    func setMockMovementEnabled(_ isEnabled: Bool) {
        isMockMovementEnabled = isEnabled
    }

    func addMockDistance(_ meters: Double = 100) {
        guard phase == .walking, var currentSession = session else { return }
        currentSession.distance += meters
        session = currentSession
        hasMeaningfulMovement = true
        lastMeaningfulMovementDate = Date()
        persistActiveWalk()
        syncLiveActivity(force: true)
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

        appendRouteCoordinate(userCoordinate)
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
            transition(
                to: nextBehavior,
                feedback: nextBehavior == .goingAhead ? .separation : nil
            )
        }
    }

    func forceBehavior(_ newBehavior: YangpacaBehavior) {
        guard phase == .walking else { return }
        if newBehavior == .discovering {
            triggerDiscovery()
        } else {
            transition(
                to: newBehavior,
                feedback: newBehavior == .goingAhead ? .separation : nil
            )
        }
    }

    func triggerDiscovery() {
        guard phase == .walking else { return }
        beginDiscovery()
    }

    func acknowledgeCurrentReaction(source: WalkReactionSource = .inApp) {
        guard let currentReaction else { return }
        markReactionResponded(currentReaction, source: source)

        switch currentReaction {
        case .goingAhead:
            transition(to: .lookingBack)
        case .waiting:
            transition(to: .following)
        case .discovery:
            break
        }
    }

    func handleExternalReaction(source: WalkReactionSource) {
        acknowledgeCurrentReaction(source: source)
    }

    func viewTogether() {
        guard phase == .discovered else { return }
        discoveryReturnTask?.cancel()
        markReactionResponded(.discovery, source: .inApp)
        phase = .viewingTogether
        persistActiveWalk()
        syncLiveActivity(force: true)
    }

    func sendHeart() {
        guard phase == .viewingTogether else { return }
        heartCount += 1
        behavior = .reacting
        reactionMessage = heartCount == 1
            ? "양파카가 하트를 받고 활짝 웃어요!"
            : "양파카가 더 가까이 다가와 기뻐해요!"
        syncLiveActivity(force: true)
    }

    func returnToWalk() {
        guard phase == .discovered || phase == .viewingTogether else { return }
        discoveryReturnTask?.cancel()
        markReactionResponded(.discovery, source: .inApp)
        beginReturningToWalk()

        discoveryReturnTask = Task { @MainActor [weak self] in
            guard let self else { return }
            guard await self.pause(seconds: 2) else { return }
            guard self.phase == .walking else { return }
            self.transition(to: .following, feedback: .reunion)
        }
    }

    func requestWalkEnd() {
        guard phase == .walking else { return }
        discoveryReturnTask?.cancel()
        movementTask?.cancel()
        behavior = .waiting
        phase = .ending
        persistActiveWalk()
        syncLiveActivity(force: true)
    }

    func continueWalking() {
        guard phase == .ending else { return }
        didChooseExtraWalk = true
        extraWalkUntil = Date().addingTimeInterval(Self.extraWalkDuration)
        phase = .walking
        transition(to: .lookingBack)
        persistActiveWalk()
        startTestTimeline()

        Task { @MainActor [weak self] in
            guard let self else { return }
            guard await self.pause(seconds: 2) else { return }
            guard self.phase == .walking else { return }
            self.transition(to: .following)
        }
    }

    func finishWalk() {
        guard phase == .ending, var currentSession = session else { return }
        cancelRuntimeTasks()
        locationService.stop()
        currentSession.endDate = Date()
        session = currentSession
        behavior = .reacting
        phase = .finished
        WalkFeedback.play(.reunion)
        WalkReactionNotification.cancel()
        clearPersistedActiveWalk()
        saveLatestTestResult()

        Task {
            await activityManager.end(
                startedAt: currentSession.startDate,
                distance: currentSession.distance,
                reactionEvents: reactionEvents,
                didChooseExtraWalk: didChooseExtraWalk
            )
        }
    }

    func resetPrototype() {
        cancelRuntimeTasks()
        locationService.stop()
        WalkReactionNotification.cancel()
        Task { await activityManager.endImmediately() }
        clearPersistedActiveWalk()

        phase = .idle
        behavior = .following
        session = nil
        discovery = nil
        discoveryCoordinate = nil
        userCoordinate = Self.initialUserCoordinate
        yangpacaCoordinate = Self.initialYangpacaCoordinate
        routeCoordinates = []
        reactionEvents = []
        heartCount = 0
        reactionMessage = nil
        didChooseExtraWalk = false
        extraWalkUntil = nil
        circlingAngle = 0
        locationState = .idle
        isMockMovementEnabled = false
        lastAcceptedLocation = nil
    }

    private func startTestTimeline() {
        timelineTask?.cancel()
        timelineTask = Task { @MainActor [weak self] in
            guard let self else { return }

            while !Task.isCancelled, self.session?.endDate == nil {
                let now = Date()
                guard let session = self.session else { return }
                let elapsed = now.timeIntervalSince(session.startDate)

                if self.extraWalkUntil == nil {
                    if elapsed >= Self.aheadReactionTime,
                       !self.hasPresented(.goingAhead),
                       self.phase == .walking {
                        self.presentReaction(.goingAhead)
                    }

                    if let event = self.event(for: .goingAhead),
                       !event.didRespond,
                       now.timeIntervalSince(event.presentedAt) >= 5,
                       self.behavior == .goingAhead {
                        self.transition(to: .lookingBack)
                    }

                    let stoppedNaturally = self.hasMeaningfulMovement
                        && now.timeIntervalSince(self.lastMeaningfulMovementDate ?? now) >= 3
                    if elapsed >= Self.waitingReactionEarliestTime,
                       !self.hasPresented(.waiting),
                       self.phase == .walking,
                       (stoppedNaturally || elapsed >= Self.waitingReactionFallbackTime) {
                        self.presentReaction(.waiting)
                    }

                    if let event = self.event(for: .waiting),
                       !event.didRespond,
                       now.timeIntervalSince(event.presentedAt) >= 5,
                       self.behavior == .waiting {
                        self.transition(to: .wandering)
                    }

                    if elapsed >= Self.discoveryReactionTime,
                       !self.hasPresented(.discovery),
                       self.phase == .walking {
                        self.beginDiscovery()
                    }

                    if elapsed >= Self.testEndPromptTime,
                       self.hasPresented(.discovery),
                       self.phase == .walking {
                        self.requestWalkEnd()
                    }
                } else if let extraWalkUntil = self.extraWalkUntil,
                          now >= extraWalkUntil,
                          self.phase == .walking {
                    self.requestWalkEnd()
                }

                guard await self.pause(seconds: 0.5) else { return }
            }
        }
    }

    private func presentReaction(_ kind: WalkReactionKind) {
        recordReactionPresented(kind)

        switch kind {
        case .goingAhead:
            transition(to: .goingAhead, feedback: .separation)
        case .waiting:
            transition(to: .waiting)
        case .discovery:
            beginDiscovery()
        }
    }

    private func recordReactionPresented(_ kind: WalkReactionKind) {
        guard !hasPresented(kind) else { return }
        reactionEvents.append(
            WalkReactionEvent(
                kind: kind,
                presentedAt: Date(),
                respondedAt: nil,
                responseSource: nil
            )
        )
        persistActiveWalk()
    }

    private func markReactionResponded(_ kind: WalkReactionKind, source: WalkReactionSource) {
        guard let index = reactionEvents.firstIndex(where: { $0.kind == kind }),
              reactionEvents[index].respondedAt == nil else { return }

        reactionEvents[index].respondedAt = Date()
        reactionEvents[index].responseSource = source
        WalkFeedback.play(.reunion)
        persistActiveWalk()
        syncLiveActivity(force: true)
    }

    private func hasPresented(_ kind: WalkReactionKind) -> Bool {
        reactionEvents.contains(where: { $0.kind == kind })
    }

    private func event(for kind: WalkReactionKind) -> WalkReactionEvent? {
        reactionEvents.first(where: { $0.kind == kind })
    }

    private func beginDiscovery() {
        guard phase == .walking else { return }
        recordReactionPresented(.discovery)
        discovery = .sample
        discoveryCoordinate = coordinate(from: userCoordinate, northMeters: 22, eastMeters: 12)
        heartCount = 0
        reactionMessage = nil
        behavior = .discovering
        updateYangpacaCoordinate()
        phase = .discovered
        WalkFeedback.play(.discovery)
        persistActiveWalk()
        syncLiveActivity(force: true)

        discoveryReturnTask?.cancel()
        discoveryReturnTask = nil
    }

    private func beginReturningToWalk() {
        discovery = nil
        discoveryCoordinate = nil
        reactionMessage = nil
        phase = .walking
        transition(to: .returning)
    }

    private func pause(seconds: Double) async -> Bool {
        do {
            try await Task<Never, Never>.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        } catch {
            return false
        }
        return !Task.isCancelled
    }

    private func transition(to newBehavior: YangpacaBehavior, feedback: WalkFeedback.Kind? = nil) {
        behavior = newBehavior
        updateYangpacaCoordinate()
        if let feedback {
            WalkFeedback.play(feedback)
        }
        persistActiveWalk()
        syncLiveActivity(force: true)
    }

    private func receive(_ location: CLLocation) {
        guard session?.endDate == nil,
              phase != .idle,
              phase != .finished,
              location.horizontalAccuracy >= 0,
              location.horizontalAccuracy <= 65,
              abs(location.timestamp.timeIntervalSinceNow) <= 20 else { return }

        locationState = .active
        isMockMovementEnabled = false

        guard let previousLocation = lastAcceptedLocation else {
            lastAcceptedLocation = location
            lastMeaningfulMovementDate = location.timestamp
            userCoordinate = location.coordinate
            routeCoordinates = [location.coordinate]
            updateYangpacaCoordinate(immediately: true)
            persistActiveWalk()
            syncLiveActivity(force: true)
            return
        }

        let segmentDistance = location.distance(from: previousLocation)
        guard segmentDistance <= 120 else {
            lastAcceptedLocation = location
            return
        }

        lastAcceptedLocation = location
        userCoordinate = location.coordinate

        if segmentDistance >= 1.5, var currentSession = session {
            currentSession.distance += segmentDistance
            session = currentSession
            hasMeaningfulMovement = true
            lastMeaningfulMovementDate = location.timestamp
            appendRouteCoordinate(location.coordinate)
        }

        if phase == .walking {
            if distance(from: userCoordinate, to: yangpacaCoordinate) > maximumBehaviorRadius {
                transition(to: .returning)
            } else {
                updateYangpacaCoordinate()
            }
        }

        persistActiveWalk()
        syncLiveActivity(force: segmentDistance >= 8)
    }

    private func appendRouteCoordinate(_ coordinate: CLLocationCoordinate2D) {
        routeCoordinates.append(coordinate)
        if routeCoordinates.count > 600 {
            routeCoordinates.removeFirst(routeCoordinates.count - 600)
        }
    }

    private func syncLiveActivity(force: Bool = false) {
        guard let session else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastLiveActivityUpdate) >= 5 else { return }
        lastLiveActivityUpdate = now

        let currentBehavior = behavior
        let distance = session.distance
        let separationDistance = self.distance(from: userCoordinate, to: yangpacaCoordinate)
        let events = reactionEvents
        let activeReaction = currentReaction

        Task {
            await activityManager.update(
                startedAt: session.startDate,
                behavior: currentBehavior,
                distance: distance,
                separationDistance: separationDistance,
                reactionEvents: events,
                activeReaction: activeReaction
            )
        }
    }

    private func updateYangpacaCoordinate(immediately: Bool = false) {
        let target: CLLocationCoordinate2D?

        switch behavior {
        case .following:
            target = coordinate(from: userCoordinate, northMeters: -Double.random(in: 6...10), eastMeters: Double.random(in: -3...3))
        case .goingAhead:
            target = coordinate(from: userCoordinate, northMeters: aheadDistance, eastMeters: Double.random(in: -4...4))
        case .lookingBack:
            target = coordinate(from: userCoordinate, northMeters: aheadDistance - 2, eastMeters: 0)
        case .waiting:
            target = nil
        case .wandering:
            target = randomCoordinate(inside: wanderingRange)
        case .circling:
            circlingAngle += .pi / 3
            target = coordinate(from: userCoordinate, northMeters: cos(circlingAngle) * circlingRadius, eastMeters: sin(circlingAngle) * circlingRadius)
        case .returning:
            target = coordinate(from: userCoordinate, northMeters: -6, eastMeters: 3)
        case .discovering:
            guard let discoveryCoordinate else { return }
            target = coordinate(from: discoveryCoordinate, northMeters: -3, eastMeters: -2)
        case .suggesting:
            target = coordinate(from: userCoordinate, northMeters: 27, eastMeters: 8)
        case .reacting:
            target = coordinate(from: userCoordinate, northMeters: -4, eastMeters: 2)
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
                guard await self?.pause(seconds: 0.14) == true,
                      let self else { return }
                let linearProgress = Double(step) / Double(stepCount)
                let easedProgress = linearProgress * linearProgress * (3 - 2 * linearProgress)
                self.yangpacaCoordinate = self.interpolatedCoordinate(from: start, to: target, progress: easedProgress)
            }

            self?.syncLiveActivity(force: true)
        }
    }

    private func randomCoordinate(inside range: ClosedRange<Double>) -> CLLocationCoordinate2D {
        let radius = Double.random(in: range)
        let angle = Double.random(in: 0..<(2 * .pi))
        return coordinate(from: userCoordinate, northMeters: cos(angle) * radius, eastMeters: sin(angle) * radius)
    }

    private func coordinateLimitedToBehaviorRadius(_ target: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let targetDistance = distance(from: userCoordinate, to: target)
        guard targetDistance > maximumBehaviorRadius else { return target }
        return interpolatedCoordinate(from: userCoordinate, to: target, progress: maximumBehaviorRadius / targetDistance)
    }

    private func interpolatedCoordinate(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D, progress: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: start.latitude + (end.latitude - start.latitude) * progress,
            longitude: start.longitude + (end.longitude - start.longitude) * progress
        )
    }

    private func coordinate(from origin: CLLocationCoordinate2D, northMeters: Double, eastMeters: Double) -> CLLocationCoordinate2D {
        let latitudeDelta = northMeters / 111_111
        let longitudeMetersPerDegree = 111_111 * cos(origin.latitude * .pi / 180)
        let longitudeDelta = eastMeters / longitudeMetersPerDegree
        return CLLocationCoordinate2D(latitude: origin.latitude + latitudeDelta, longitude: origin.longitude + longitudeDelta)
    }

    private func distance(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> CLLocationDistance {
        MKMapPoint(start).distance(to: MKMapPoint(end))
    }

    private func cancelRuntimeTasks() {
        timelineTask?.cancel()
        movementTask?.cancel()
        discoveryReturnTask?.cancel()
        timelineTask = nil
        movementTask = nil
        discoveryReturnTask = nil
    }

    private func persistActiveWalk() {
        guard let session, session.endDate == nil, phase != .idle, phase != .finished else { return }
        let state = PersistedWalkState(
            startDate: session.startDate,
            distance: session.distance,
            latitude: userCoordinate.latitude,
            longitude: userCoordinate.longitude,
            behavior: behavior,
            reactionEvents: reactionEvents,
            didChooseExtraWalk: didChooseExtraWalk,
            extraWalkUntil: extraWalkUntil
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        UserDefaults.standard.set(data, forKey: Self.activeWalkStorageKey)
    }

    private func restoreActiveWalkIfNeeded() {
        guard let data = UserDefaults.standard.data(forKey: Self.activeWalkStorageKey),
              let state = try? JSONDecoder().decode(PersistedWalkState.self, from: data),
              Date().timeIntervalSince(state.startDate) < 4 * 60 * 60 else {
            clearPersistedActiveWalk()
            return
        }

        session = WalkSession(startDate: state.startDate, endDate: nil, distance: state.distance)
        userCoordinate = CLLocationCoordinate2D(latitude: state.latitude, longitude: state.longitude)
        routeCoordinates = [userCoordinate]
        behavior = state.behavior
        reactionEvents = state.reactionEvents
        didChooseExtraWalk = state.didChooseExtraWalk
        extraWalkUntil = state.extraWalkUntil

        if state.behavior == .discovering {
            discovery = .sample
            discoveryCoordinate = coordinate(from: userCoordinate, northMeters: 22, eastMeters: 12)
            phase = .discovered
        } else {
            phase = .walking
        }

        updateYangpacaCoordinate(immediately: true)
        lastAcceptedLocation = CLLocation(latitude: state.latitude, longitude: state.longitude)
        lastMeaningfulMovementDate = Date()
        locationService.start()
        startTestTimeline()
        syncLiveActivity(force: true)
    }

    private func clearPersistedActiveWalk() {
        UserDefaults.standard.removeObject(forKey: Self.activeWalkStorageKey)
    }

    private func saveLatestTestResult() {
        guard let session else { return }
        let result = WalkTestResult(
            startedAt: session.startDate,
            endedAt: session.endDate ?? Date(),
            distance: session.distance,
            reactionEvents: reactionEvents,
            didChooseExtraWalk: didChooseExtraWalk
        )
        guard let data = try? JSONEncoder().encode(result) else { return }
        UserDefaults.standard.set(data, forKey: Self.latestTestResultStorageKey)
    }

    private let maximumBehaviorRadius = 30.0
    private let aheadDistance = 24.0
    private let wanderingRange = 12.0...26.0
    private let circlingRadius = 18.0

    private static let aheadReactionTime = 7.0
    private static let waitingReactionEarliestTime = 15.0
    private static let waitingReactionFallbackTime = 24.0
    private static let discoveryReactionTime = 35.0
    private static let testEndPromptTime = 50.0
    private static let extraWalkDuration = 120.0
    private static let activeWalkStorageKey = "walk.active-state.v2"
    private static let latestTestResultStorageKey = "walk.latest-test-result.v1"

    private static let initialUserCoordinate = CLLocationCoordinate2D(latitude: 36.0140, longitude: 129.3230)
    private static let initialYangpacaCoordinate = CLLocationCoordinate2D(latitude: 36.0139, longitude: 129.3231)
}

private struct PersistedWalkState: Codable {
    let startDate: Date
    let distance: Double
    let latitude: Double
    let longitude: Double
    let behavior: YangpacaBehavior
    let reactionEvents: [WalkReactionEvent]
    let didChooseExtraWalk: Bool
    let extraWalkUntil: Date?
}

private struct WalkTestResult: Codable {
    let startedAt: Date
    let endedAt: Date
    let distance: Double
    let reactionEvents: [WalkReactionEvent]
    let didChooseExtraWalk: Bool
}

@MainActor
private final class WalkLocationService: NSObject, @preconcurrency CLLocationManagerDelegate {
    var onLocation: ((CLLocation) -> Void)?
    var onStateChange: ((WalkLocationState) -> Void)?

    private let manager = CLLocationManager()
    private var backgroundSession: CLBackgroundActivitySession?
    private var wantsUpdates = false

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
    }

    func start() {
        guard CLLocationManager.locationServicesEnabled() else {
            onStateChange?(.unavailable)
            return
        }

        wantsUpdates = true
        switch manager.authorizationStatus {
        case .notDetermined:
            onStateChange?(.requesting)
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            beginUpdates()
        case .denied, .restricted:
            onStateChange?(.denied)
        @unknown default:
            onStateChange?(.unavailable)
        }
    }

    func stop() {
        wantsUpdates = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        backgroundSession?.invalidate()
        backgroundSession = nil
        onStateChange?(.idle)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard wantsUpdates else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            beginUpdates()
        case .denied, .restricted:
            onStateChange?(.denied)
        case .notDetermined:
            onStateChange?(.requesting)
        @unknown default:
            onStateChange?(.unavailable)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard wantsUpdates, let location = locations.last else { return }
        onLocation?(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard (error as? CLError)?.code != .locationUnknown else { return }
        onStateChange?(.unavailable)
    }

    private func beginUpdates() {
        guard wantsUpdates else { return }
        manager.allowsBackgroundLocationUpdates = true
        if backgroundSession == nil {
            backgroundSession = CLBackgroundActivitySession()
        }
        manager.startUpdatingLocation()
        onStateChange?(.active)
    }
}

@MainActor
private enum WalkFeedback {
    enum Kind {
        case separation
        case discovery
        case reunion
    }

    private static let aheadGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private static let discoveryGenerator = UINotificationFeedbackGenerator()
    private static let successGenerator = UINotificationFeedbackGenerator()
    private static var discoveryAudioPlayer: AVAudioPlayer?

    static func prepare() {
        aheadGenerator.prepare()
        discoveryGenerator.prepare()
        successGenerator.prepare()
        prepareDiscoveryAudio()
    }

    static func play(_ kind: Kind) {
        switch kind {
        case .separation:
            // 먼저 달려가는 느낌이 즉시 전달되도록 강한 단발 햅틱을 사용한다.
            aheadGenerator.impactOccurred(intensity: 1)
            aheadGenerator.prepare()
        case .discovery:
            // 발견은 앞서가기와 구분되는 경고 패턴으로 전달한다.
            discoveryGenerator.notificationOccurred(.warning)
            discoveryGenerator.prepare()
            playDiscoveryAudioIfActive()
        case .reunion:
            successGenerator.notificationOccurred(.success)
            successGenerator.prepare()
        }
    }

    private static func prepareDiscoveryAudio() {
        guard discoveryAudioPlayer == nil,
              let audioURL = Bundle.main.url(
                forResource: "YangpacaDiscovery",
                withExtension: "caf"
              ) else { return }

        do {
            let player = try AVAudioPlayer(contentsOf: audioURL)
            player.prepareToPlay()
            discoveryAudioPlayer = player
        } catch {
            discoveryAudioPlayer = nil
        }
    }

    private static func playDiscoveryAudioIfActive() {
        guard UIApplication.shared.applicationState == .active else { return }
        prepareDiscoveryAudio()
        discoveryAudioPlayer?.currentTime = 0
        discoveryAudioPlayer?.play()
    }
}

private enum WalkReactionNotification {
    private static let aheadIdentifier = "walk.reaction.ahead"
    private static let discoveryIdentifier = "walk.reaction.discovery"

    static func schedule(
        aheadAfter aheadDelay: TimeInterval,
        discoveryAfter discoveryDelay: TimeInterval
    ) {
        cancel()

        Task {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else { return }

            let aheadContent = UNMutableNotificationContent()
            aheadContent.title = "양파카가 먼저 달려가요!"
            aheadContent.body = "앞에서 기다리는 양파카를 확인해 보세요."
            aheadContent.sound = .default
            aheadContent.userInfo = [
                "destination": "walk",
                "walkAction": "notification",
                "walkReaction": WalkReactionKind.goingAhead.rawValue
            ]

            let discoveryContent = UNMutableNotificationContent()
            discoveryContent.title = "양파카가 뭔가 발견했어요!"
            discoveryContent.body = "Live Activity나 알림을 눌러 양파카를 확인해 보세요."
            discoveryContent.sound = UNNotificationSound(
                named: UNNotificationSoundName(rawValue: "YangpacaDiscovery.caf")
            )
            discoveryContent.userInfo = [
                "destination": "walk",
                "walkAction": "notification",
                "walkReaction": WalkReactionKind.discovery.rawValue
            ]

            let aheadRequest = UNNotificationRequest(
                identifier: aheadIdentifier,
                content: aheadContent,
                trigger: UNTimeIntervalNotificationTrigger(
                    timeInterval: max(1, aheadDelay),
                    repeats: false
                )
            )
            let discoveryRequest = UNNotificationRequest(
                identifier: discoveryIdentifier,
                content: discoveryContent,
                trigger: UNTimeIntervalNotificationTrigger(
                    timeInterval: max(1, discoveryDelay),
                    repeats: false
                )
            )

            try? await center.add(aheadRequest)
            try? await center.add(discoveryRequest)
        }
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        let identifiers = [aheadIdentifier, discoveryIdentifier]
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}

@MainActor
private final class WalkActivityManager {
    private var activity: Activity<WalkActivityAttributes>?

    func start(
        startedAt: Date,
        behavior: YangpacaBehavior,
        distance: Double,
        separationDistance: Double,
        reactionEvents: [WalkReactionEvent],
        activeReaction: WalkReactionKind?
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        await endImmediately()

        do {
            activity = try Activity.request(
                attributes: WalkActivityAttributes(petName: "양파카"),
                content: content(
                    startedAt: startedAt,
                    behavior: behavior,
                    distance: distance,
                    separationDistance: separationDistance,
                    reactionEvents: reactionEvents,
                    activeReaction: activeReaction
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
        distance: Double,
        separationDistance: Double,
        reactionEvents: [WalkReactionEvent],
        activeReaction: WalkReactionKind?
    ) async {
        guard let currentActivity = activity ?? Activity<WalkActivityAttributes>.activities.first else { return }
        activity = currentActivity
        await currentActivity.update(
            content(
                startedAt: startedAt,
                behavior: behavior,
                distance: distance,
                separationDistance: separationDistance,
                reactionEvents: reactionEvents,
                activeReaction: activeReaction
            )
        )
    }

    func end(
        startedAt: Date,
        distance: Double,
        reactionEvents: [WalkReactionEvent],
        didChooseExtraWalk: Bool
    ) async {
        let respondedCount = reactionEvents.filter(\.didRespond).count
        let finalContent = ActivityContent(
            state: WalkActivityAttributes.ContentState(
                behaviorTitle: "산책 완료",
                message: didChooseExtraWalk
                    ? "양파카와 2분 더 걷기를 선택했어요!"
                    : "양파카 반응 \(respondedCount)/3회에 답했어요.",
                startedAt: startedAt,
                distance: distance,
                separationDistance: 0,
                isDiscovering: false,
                reactionProgress: respondedCount,
                reactionTotal: WalkReactionKind.allCases.count,
                needsAttention: false,
                actionTitle: nil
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
        distance: Double,
        separationDistance: Double,
        reactionEvents: [WalkReactionEvent],
        activeReaction: WalkReactionKind?
    ) -> ActivityContent<WalkActivityAttributes.ContentState> {
        let respondedCount = reactionEvents.filter(\.didRespond).count
        let activeEvent = activeReaction.flatMap { kind in
            reactionEvents.first(where: { $0.kind == kind })
        }
        let needsAttention = activeEvent?.didRespond == false

        return ActivityContent(
            state: WalkActivityAttributes.ContentState(
                behaviorTitle: behavior.title,
                message: behavior.message,
                startedAt: startedAt,
                distance: distance,
                separationDistance: separationDistance,
                isDiscovering: behavior == .discovering,
                reactionProgress: respondedCount,
                reactionTotal: WalkReactionKind.allCases.count,
                needsAttention: needsAttention,
                actionTitle: needsAttention ? activeReaction?.actionTitle : nil
            ),
            staleDate: behavior == .discovering ? nil : Date().addingTimeInterval(90),
            relevanceScore: behavior == .discovering || needsAttention ? 100 : 60
        )
    }
}
