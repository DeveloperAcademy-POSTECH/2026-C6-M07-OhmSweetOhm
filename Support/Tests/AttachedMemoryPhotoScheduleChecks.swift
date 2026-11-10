import Foundation
@main struct AttachedMemoryPhotoScheduleChecks {
    static func main() {
        var schedule = AttachedMemoryPhotoSchedule(startedAt: 100, delay: 7)
        precondition(!schedule.requestIfReady(at: 104.9, eyesOpen: true, cameraReady: true))
        precondition(!schedule.requestIfReady(at: 107, eyesOpen: false, cameraReady: true))
        precondition(!schedule.requestIfReady(at: 107.1, eyesOpen: true, cameraReady: false))
        precondition(schedule.requestIfReady(at: 107.2, eyesOpen: true, cameraReady: true))
        precondition(!schedule.requestIfReady(at: 108, eyesOpen: true, cameraReady: true))
        var expired = AttachedMemoryPhotoSchedule(startedAt: 0, delay: 5)
        precondition(!expired.requestIfReady(at: 10.1, eyesOpen: true, cameraReady: true))
        precondition(!expired.requestIfReady(at: .nan, eyesOpen: true, cameraReady: true))
        precondition(AttachedMemoryPhotoSchedule(startedAt: 0, delay: 0).delay == 5)
        precondition(AttachedMemoryPhotoSchedule(startedAt: 0, delay: 20).delay == 10)
        for _ in 0..<100 {
            let delay = AttachedMemoryPhotoSchedule().delay
            precondition((5...10).contains(delay))
        }
        var nextVisit = AttachedMemoryPhotoSchedule(startedAt: 200, delay: 5)
        precondition(nextVisit.requestIfReady(at: 205, eyesOpen: true, cameraReady: true))
        print("PASS: random 5–10 second window, open-eye/camera gating, one photo, expiry and new visits")
    }
}
