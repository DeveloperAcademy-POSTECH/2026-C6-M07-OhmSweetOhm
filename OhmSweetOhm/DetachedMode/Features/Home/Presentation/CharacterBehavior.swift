import Foundation
import Combine

enum CharacterBehavior: String, CaseIterable, Identifiable {
    case idle, walking, peeking, photo, murmuring, stretching, neck, returning
    var id: String { rawValue }
    static var previews: [Self] { [.idle, .walking, .peeking, .photo, .murmuring, .stretching, .neck] }
    var title: String {
        switch self {
        case .idle: "빈 구슬 쓰다듬기"
        case .walking: "수납장으로 걷기"
        case .peeking: "수납장 기웃거리기"
        case .photo: "사진 기억 구슬 보기"
        case .murmuring: "구슬에 중얼거리기"
        case .stretching: "가볍게 기지개"
        case .neck: "목 늘리기 연습"
        case .returning: "자리로 돌아오기"
        }
    }
    var resource: String {
        switch self {
        case .idle, .photo: "BehaviorIdle"
        case .walking, .returning: "BehaviorWalk"
        case .peeking: "BehaviorPeek"
        case .murmuring: "BehaviorMurmur"
        case .stretching: "BehaviorStretch"
        case .neck: "BehaviorNeck"
        }
    }
    var duration: TimeInterval {
        switch self {
        case .walking, .returning: 3.84
        case .peeking: 3.20
        case .stretching: 3.38
        case .neck: 3.36
        default: 2.8
        }
    }
}

/// Single scheduler: temporary gestures finish before the time-based home state resumes.
@MainActor
final class CharacterBehaviorController: ObservableObject {
    @Published private(set) var action: CharacterBehavior = .idle
    @Published private(set) var playbackID = UUID()
    @Published private(set) var actorX = 515.0
    @Published private(set) var shelfArrivalCount = 0
    @Published private(set) var isPreviewing = false
    private(set) var nextNeckAt: Date
    private let defaults: UserDefaults
    private let random: () -> Double
    private var nextPeekAt: Date
    private var pausedAt: Date?
    private var startedAt: Date?
    private var endsAt: Date?
    private var travelFrom = 515.0
    private var travelTo = 515.0
    private var latestAddedAt: Date?
    private var latestDetachedAt: Date?
    private enum Completion { case base, peek, openShelf, returnHome, previewPeek, resumeJourney }
    private var completion: Completion = .base
    private var interruptedJourney: (action: CharacterBehavior, remaining: TimeInterval, completion: Completion)?
    private static let neckKey = "yangpaca.behavior.nextNeckAt.v1"

    init(defaults: UserDefaults = .standard, now: Date = Date(), random: @escaping () -> Double = { Double.random(in: 0..<1) }) {
        self.defaults = defaults
        self.random = random
        nextNeckAt = defaults.object(forKey: Self.neckKey) as? Date ?? now.addingTimeInterval(3600)
        nextPeekAt = now.addingTimeInterval(60 + random() * 120)
        defaults.set(nextNeckAt, forKey: Self.neckKey)
    }

    static func baseAction(now: Date, addedAt: Date?, detachedAt: Date?) -> CharacterBehavior {
        if let detachedAt, (0..<1800).contains(now.timeIntervalSince(detachedAt)) { return .murmuring }
        if let addedAt, (0..<7200).contains(now.timeIntervalSince(addedAt)) { return .photo }
        return .idle
    }

    func tick(now: Date, addedAt: Date?, detachedAt: Date?, visible: Bool) {
        latestAddedAt = addedAt
        latestDetachedAt = detachedAt
        guard visible else { if pausedAt == nil { pausedAt = now }; return }
        if let pause = pausedAt {
            let elapsed = max(0, now.timeIntervalSince(pause))
            if let start = startedAt { startedAt = start.addingTimeInterval(elapsed) }
            if let end = endsAt { endsAt = end.addingTimeInterval(elapsed) }
            pausedAt = nil
        }
        if let start = startedAt, let end = endsAt {
            let progress = min(1, max(0, now.timeIntervalSince(start) / max(0.01, end.timeIntervalSince(start))))
            if action == .walking || action == .returning { actorX = travelFrom + (travelTo - travelFrom) * progress }
            if now >= end { finish(now: now) }
            return
        }
        guard !isPreviewing else { return }
        let base = Self.baseAction(now: now, addedAt: latestAddedAt, detachedAt: latestDetachedAt)
        // Detach's fixed 30-minute state defers incidental/hourly gestures, not user input.
        if base != .murmuring, now >= nextNeckAt {
            nextNeckAt = now.addingTimeInterval(3600)
            defaults.set(nextNeckAt, forKey: Self.neckKey)
            start(.neck, then: .base, now: now)
            return
        }
        if base != .murmuring, now >= nextPeekAt {
            nextPeekAt = now.addingTimeInterval(60 + random() * 120)
            if random() < 0.35 { start(.walking, then: .peek, now: now); return }
        }
        setAction(base)
    }

    func touch(now: Date = Date()) {
        guard action != .stretching else { return }
        isPreviewing = false
        if (action == .walking || action == .returning), let end = endsAt {
            interruptedJourney = (action, max(0.1, end.timeIntervalSince(now)), completion)
            start(.stretching, then: .resumeJourney, now: now)
        } else {
            start(.stretching, then: actorX < 500 ? .returnHome : .base, now: now)
        }
    }

    func visitShelf(now: Date = Date()) {
        guard action != .walking else { return }
        isPreviewing = false
        start(.walking, then: .openShelf, now: now)
    }

    #if DEBUG
    func preview(_ action: CharacterBehavior, now: Date = Date()) {
        isPreviewing = true
        pausedAt = nil
        startedAt = nil; endsAt = nil
        actorX = action == .peeking ? 415 : 515
        if action == .walking { start(.walking, then: .previewPeek, now: now) }
        else { setAction(action, restart: true) }
    }
    func resumeAutomatic(now: Date = Date()) {
        isPreviewing = false
        startedAt = nil; endsAt = nil
        if actorX < 500 { start(.returning, then: .base, now: now) }
        else { setAction(Self.baseAction(now: now, addedAt: latestAddedAt, detachedAt: latestDetachedAt), restart: true) }
    }
    #endif

    private func setAction(_ newAction: CharacterBehavior, restart: Bool = false) {
        guard action != newAction || restart else { return }
        action = newAction
        playbackID = UUID()
    }
    private func start(_ newAction: CharacterBehavior, then: Completion, now: Date, duration: TimeInterval? = nil) {
        travelFrom = actorX
        travelTo = newAction == .walking ? 415 : newAction == .returning ? 515 : actorX
        completion = then
        startedAt = now
        endsAt = now.addingTimeInterval(duration ?? newAction.duration)
        setAction(newAction, restart: true)
    }
    private func finish(now: Date) {
        let next = completion
        startedAt = nil; endsAt = nil
        switch next {
        case .peek: start(.peeking, then: .returnHome, now: now)
        case .openShelf:
            start(.peeking, then: .returnHome, now: now)
            shelfArrivalCount += 1
        case .returnHome: start(.returning, then: .base, now: now)
        case .previewPeek: setAction(.peeking, restart: true)
        case .resumeJourney:
            if let journey = interruptedJourney {
                interruptedJourney = nil
                start(journey.action, then: journey.completion, now: now, duration: journey.remaining)
            } else { setAction(Self.baseAction(now: now, addedAt: latestAddedAt, detachedAt: latestDetachedAt)) }
        case .base:
            setAction(Self.baseAction(now: now, addedAt: latestAddedAt, detachedAt: latestDetachedAt))
        }
    }
}

/// World-space depth affects only the actor; the main orb has a fixed placement.
/// actorX 515 = home (front-left, beside the orb), 415 = in front of the cabinet.
struct CharacterPlacement {
    static let homeX = 468.0, homeGroundY = 1250.0
    // Reference composition: 402 × 874, with the orb beside the right paw.
    static let orbWidth = 235.0, orbHeight = 257.0
    static let orbOffsetX = 216.5, orbOffsetY = -116.1
    static let shelfX = 326.0, shelfGroundY = 1075.0
    let x: Double
    let groundY: Double
    let scale: Double
    init(actorX: Double) {
        let depth = min(1, max(0, (515 - actorX) / 100))
        x = Self.homeX + (Self.shelfX - Self.homeX) * depth
        groundY = Self.homeGroundY + (Self.shelfGroundY - Self.homeGroundY) * depth
        scale = 1 - 0.36 * depth
    }
}
