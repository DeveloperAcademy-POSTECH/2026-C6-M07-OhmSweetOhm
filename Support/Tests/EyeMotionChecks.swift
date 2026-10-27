import Foundation
import CoreGraphics

@main
struct EyeMotionChecks {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        precondition(condition(), message)
    }

    static func main() {
        checkListeningGaze()
        checkFixationAndPursuit()
        checkLossAndReacquisition()
        checkFrameRateIndependence()
        checkBlinkCoordination()
        print("PASS: stable fixation, slow/fast pursuit, no overshoot, brief detection loss, delayed return, reacquisition, frame-rate independence, and bounded gaze-aware blinking")
    }

    static func checkListeningGaze() {
        let source = CGSize(width: 100, height: -40)
        require(OSOListeningGaze.offset(from: source, attention: 0, listening: 0, at: 1) == source,
                "Normal gaze must be unchanged outside listening")
        for step in 0...500 {
            let gaze = OSOListeningGaze.offset(from: source, attention: 0, listening: 1, at: Double(step) / 10)
            require(abs(gaze.width) <= 2.50001 && abs(gaze.height) <= 1.00001,
                    "Listening fixes pupils near center with bounded micro motion")
        }
        require(OSOListeningGaze.offset(from: source, attention: 0, listening: 1, at: 0) == .zero,
                "Reduce Motion uses a still central gaze")
        require(OSOListeningGaze.offset(from: source, attention: 1, listening: 0, at: 1) == .zero,
                "Existing emotional gaze locks remain effective")
    }

    static func checkFixationAndPursuit() {
        var motion = OSOGazeMotion()
        motion.receive(.zero, at: 0)
        _ = motion.advance(to: 0.11)
        // A resting hand jitters around the same point for several seconds.
        for frame in 7 ... 180 {
            let time = Double(frame) / 60
            if frame % 4 == 0 {
                motion.receive(CGSize(width: frame % 8 == 0 ? 6 : -6, height: 2), at: time)
            }
            let offset = motion.advance(to: time)
            require(offset == .zero, "Small camera jitter must not drag a fixated gaze")
        }
        // Genuine slow movement must accumulate until it leaves fixation.
        for frame in 181 ... 300 {
            let time = Double(frame) / 60
            if frame % 4 == 0 {
                motion.receive(CGSize(width: Double(frame - 180) / 3, height: 0), at: time)
            }
            let offset = motion.advance(to: time)
            require(offset.width >= 0 && offset.width <= 40, "Pursuit must not overshoot")
        }
        require(motion.offset.width > 30, "Slow intentional movement must not stick in the dead zone")
        // Move quickly in the opposite direction, then hold still.
        for frame in 301 ... 360 {
            let time = Double(frame) / 60
            if frame % 4 == 0 { motion.receive(CGSize(width: -35, height: 0), at: time) }
            let offset = motion.advance(to: time)
            require(offset.width >= -35 && offset.width <= 40, "Fast pursuit must not overshoot")
            if frame == 324 { require(offset.width < -25, "A fast hand must be followed without prolonged lag") }
        }
        require(motion.phase == .fixating, "A stationary hand must return to fixation")
    }

    static func checkLossAndReacquisition() {
        var motion = OSOGazeMotion()
        motion.receive(CGSize(width: 80, height: 20), at: 0)
        _ = motion.advance(to: 0.11)
        let held = motion.advance(to: 0.7)
        require(held == CGSize(width: 80, height: 20), "Brief detection loss must retain the last gaze")
        _ = motion.advance(to: 0.91)
        require(motion.phase == .returning, "A missing hand must eventually trigger return")
        _ = motion.advance(to: 1.1)
        require(motion.offset.width > 0 && motion.offset.width < 80, "Return must be gradual")
        motion.receive(CGSize(width: -50, height: 10), at: 1.12)
        _ = motion.advance(to: 1.23)
        require(hypot(motion.offset.width + 50, motion.offset.height - 10) < 0.000001, "Reacquisition must interrupt the old return")
        _ = motion.advance(to: 2.1)
        _ = motion.advance(to: 2.7)
        require(hypot(motion.offset.width, motion.offset.height) < 0.000001 && motion.phase == .searching, "A lost target must finish at neutral")
        motion.reset()
        require(motion.offset == .zero && motion.phase == .searching, "Reset must clear gaze state")
    }

    static func checkFrameRateIndependence() {
        func replay(fps: Int) -> CGSize {
            var motion = OSOGazeMotion()
            for frame in 0 ... fps * 2 {
                let time = Double(frame) / Double(fps)
                if frame % (fps / 15) == 0 {
                    motion.receive(CGSize(width: sin(time * 2) * 50, height: cos(time * 2) * 15), at: time)
                }
                _ = motion.advance(to: time)
            }
            return motion.offset
        }
        let low = replay(fps: 30)
        let high = replay(fps: 120)
        require(hypot(low.width - high.width, low.height - high.height) < 3,
                "The same camera samples must give comparable gaze at 30 and 120 Hz")
    }

    static func checkBlinkCoordination() {
        var scheduler = OSOIdleBlinkScheduler()
        scheduler.scheduleIfNeeded(at: 0, interval: 3)
        require(!scheduler.shouldBlink(at: 2.9, phase: .fixating), "Idle blink must wait for its deadline")
        require(!scheduler.shouldBlink(at: 3, phase: .acquiring), "A large gaze shift should briefly defer blinking")
        require(scheduler.shouldBlink(at: 3.46, phase: .pursuing), "Continuous motion must not prevent blinking")
        scheduler.didBlink(at: 3.5, nextInterval: 4)
        scheduler.observe(.acquiring, at: 3.6, blinkAfterSettling: true, settlingDelay: 0.2)
        scheduler.observe(.fixating, at: 3.8, blinkAfterSettling: true, settlingDelay: 0.2)
        require(!scheduler.shouldBlink(at: 4.1, phase: .fixating), "Settling must respect the blink refractory period")
        require(!scheduler.shouldBlink(at: 5.49, phase: .fixating), "Gaze settling must share the two-second cooldown")
        require(scheduler.shouldBlink(at: 5.51, phase: .fixating), "A selected settled gaze may blink before the idle deadline")

        scheduler.didBlink(at: 6, nextInterval: 4)
        scheduler.observe(.acquiring, at: 8, blinkAfterSettling: false, settlingDelay: 0.2)
        scheduler.observe(.fixating, at: 8.2, blinkAfterSettling: false, settlingDelay: 0.2)
        require(!scheduler.shouldBlink(at: 8.5, phase: .fixating), "Not every acquisition should produce a blink")
        scheduler.observe(.acquiring, at: 8.6, blinkAfterSettling: true, settlingDelay: 0.2)
        scheduler.observe(.fixating, at: 8.7, blinkAfterSettling: true, settlingDelay: 0.2)
        scheduler.observe(.holding, at: 8.8, blinkAfterSettling: true, settlingDelay: 0.2)
        require(!scheduler.shouldBlink(at: 9, phase: .holding), "Losing the hand must cancel its pending settled blink")
        require(scheduler.shouldBlink(at: 10, phase: .holding), "Canceling a settled blink must retain the ordinary idle blink")
        scheduler.didBlink(at: 10, nextInterval: 3)
        require(!scheduler.shouldBlink(at: 10.1, phase: .fixating), "An emotion-transition blink must also postpone spontaneous blinks")
    }
}
