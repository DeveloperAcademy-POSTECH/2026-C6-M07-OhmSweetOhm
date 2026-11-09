import Foundation

@main
struct CharacterBehaviorChecks {
    @MainActor static func main() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        var suites: [String] = []
        func defaults() -> UserDefaults {
            let name = "yangpaca.behavior-checks." + UUID().uuidString
            suites.append(name); return UserDefaults(suiteName: name)!
        }
        defer { for name in suites { UserDefaults.standard.removePersistentDomain(forName: name) } }
        func base(_ seconds: Double, added: Date? = t, detached: Date? = t) -> CharacterBehavior {
            CharacterBehaviorController.baseAction(now: t.addingTimeInterval(seconds), addedAt: added, detachedAt: detached)
        }
        precondition(base(0) == .murmuring)
        precondition(base(1799.99) == .murmuring)
        precondition(base(1800) == .photo, "Detach ends at 30 minutes, not at the 10-minute save completion")
        precondition(base(7199.99, detached: nil) == .photo)
        precondition(base(7200, detached: nil) == .idle)
        precondition(base(0, added: t.addingTimeInterval(1), detached: nil) == .idle, "Future dates do not trigger")

        let c = CharacterBehaviorController(defaults: defaults(), now: t, random: { 1 })
        c.tick(now: t, addedAt: t, detachedAt: t, visible: true)
        c.touch(now: t)
        precondition(c.action == .stretching)
        c.tick(now: t.addingTimeInterval(3.4), addedAt: t, detachedAt: t, visible: true)
        precondition(c.action == .murmuring, "User gestures resume the active Detach state")

        let d = defaults()
        let hourly = CharacterBehaviorController(defaults: d, now: t, random: { 1 })
        hourly.tick(now: t.addingTimeInterval(3599.99), addedAt: nil, detachedAt: nil, visible: true)
        precondition(hourly.action == .idle)
        hourly.tick(now: t.addingTimeInterval(3600), addedAt: nil, detachedAt: nil, visible: true)
        precondition(hourly.action == .neck)
        hourly.tick(now: t.addingTimeInterval(3603.4), addedAt: nil, detachedAt: nil, visible: true)
        hourly.tick(now: t.addingTimeInterval(3604), addedAt: nil, detachedAt: nil, visible: true)
        precondition(hourly.action == .idle)
        let relaunched = CharacterBehaviorController(defaults: d, now: t.addingTimeInterval(3604), random: { 1 })
        precondition(relaunched.nextNeckAt == t.addingTimeInterval(7200))
        relaunched.tick(now: t.addingTimeInterval(7200), addedAt: nil, detachedAt: nil, visible: true)
        precondition(relaunched.action == .neck, "Hourly due date persists across relaunch")

        let deferred = CharacterBehaviorController(defaults: defaults(), now: t, random: { 1 })
        deferred.tick(now: t.addingTimeInterval(3600), addedAt: t, detachedAt: t.addingTimeInterval(3500), visible: true)
        precondition(deferred.action == .murmuring, "Detach defers automatic hourly practice")
        deferred.tick(now: t.addingTimeInterval(5300), addedAt: t, detachedAt: t.addingTimeInterval(3500), visible: true)
        precondition(deferred.action == .neck)

        let pause = CharacterBehaviorController(defaults: defaults(), now: t, random: { 1 })
        pause.touch(now: t)
        pause.tick(now: t.addingTimeInterval(1), addedAt: nil, detachedAt: nil, visible: false)
        pause.tick(now: t.addingTimeInterval(101), addedAt: nil, detachedAt: nil, visible: true)
        precondition(pause.action == .stretching, "Hidden screens pause one-shot animation time")
        pause.tick(now: t.addingTimeInterval(104), addedAt: nil, detachedAt: nil, visible: true)
        precondition(pause.action == .idle)

        let navigation = CharacterBehaviorController(defaults: defaults(), now: t, random: { 1 })
        navigation.visitShelf(now: t)
        navigation.tick(now: t.addingTimeInterval(1), addedAt: nil, detachedAt: nil, visible: true)
        let x = navigation.actorX
        navigation.touch(now: t.addingTimeInterval(1))
        precondition(navigation.action == .stretching && navigation.actorX == x)
        navigation.tick(now: t.addingTimeInterval(4.4), addedAt: nil, detachedAt: nil, visible: true)
        precondition(navigation.action == .walking, "Touch during travel resumes the same journey")
        navigation.tick(now: t.addingTimeInterval(7.3), addedAt: nil, detachedAt: nil, visible: true)
        precondition(navigation.shelfArrivalCount == 1 && navigation.action == .peeking)
        navigation.tick(now: t.addingTimeInterval(7.4), addedAt: nil, detachedAt: nil, visible: false)
        navigation.tick(now: t.addingTimeInterval(107.4), addedAt: nil, detachedAt: nil, visible: true)
        precondition(navigation.shelfArrivalCount == 1, "Modal presentation cannot duplicate navigation")

        let incidental = CharacterBehaviorController(defaults: defaults(), now: t, random: { 0 })
        incidental.tick(now: t.addingTimeInterval(60), addedAt: nil, detachedAt: nil, visible: true)
        precondition(incidental.action == .walking)
        incidental.tick(now: t.addingTimeInterval(63.9), addedAt: nil, detachedAt: nil, visible: true)
        precondition(incidental.action == .peeking)
        incidental.tick(now: t.addingTimeInterval(67.2), addedAt: nil, detachedAt: nil, visible: true)
        precondition(incidental.action == .returning)
        incidental.tick(now: t.addingTimeInterval(71.1), addedAt: nil, detachedAt: nil, visible: true)
        precondition(incidental.action == .idle && incidental.actorX == 515)

        #if DEBUG
        let preview = CharacterBehaviorController(defaults: defaults(), now: t, random: { 1 })
        let next = preview.nextNeckAt
        for action in CharacterBehavior.previews {
            preview.preview(action, now: t)
            precondition(preview.action == action && preview.isPreviewing)
            precondition(preview.nextNeckAt == next, "Debug previews cannot consume real hourly triggers")
        }
        preview.resumeAutomatic(now: t)
        precondition(!preview.isPreviewing)
        #endif
        let near = CharacterPlacement(actorX: 515)
        let far = CharacterPlacement(actorX: 415)
        let middle = CharacterPlacement(actorX: 465)
        precondition(near.x == 436 && far.x == 326, "Home sits mid-screen beside the orb; shelf visit stays in front of the cabinet")
        precondition(near.scale == 1 && far.scale == 0.64)
        precondition(far.groundY == 1075 && near.groundY == 1250)
        precondition(middle.scale < near.scale && middle.scale > far.scale)
        precondition(middle.groundY < near.groundY && middle.groundY > far.groundY)
        print("PASS: 30-minute/2-hour boundaries, hourly persistence and deferral, gestures, pause/resume, shelf navigation, incidental visit and debug isolation")
    }
}
