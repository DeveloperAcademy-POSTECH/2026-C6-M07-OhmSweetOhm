import Foundation
@main struct CameraCoverageChecks {
    static func main() {
        var rule = CameraCoverageRule()
        precondition(!rule.receive(coveredFraction: 0.899, at: 0))
        precondition(!rule.receive(coveredFraction: 0.9, at: 1))
        precondition(rule.receive(coveredFraction: 0.9, at: 1.5))
        precondition(!rule.receive(coveredFraction: 1, at: 5))
        precondition(!rule.receive(coveredFraction: 0.7, at: 6))
        precondition(!rule.receive(coveredFraction: 0.7, at: 6.6))
        precondition(!rule.receive(coveredFraction: 1, at: 7))
        precondition(rule.receive(coveredFraction: 1, at: 7.5))
        var brief = CameraCoverageRule()
        precondition(!brief.receive(coveredFraction: 1, at: 0))
        precondition(!brief.receive(coveredFraction: 0.5, at: 0.2))
        precondition(!brief.receive(coveredFraction: 1, at: 0.5))
        precondition(!brief.receive(coveredFraction: 1, at: 0.7))
        var onboarding = CameraCoverageRule(holdDuration: 0.1, sensitivity: .onboarding)
        precondition(!onboarding.receive(coveredFraction: 1, at: 0))
        precondition(!onboarding.receive(coveredFraction: 1, at: 0.05))
        precondition(!onboarding.receive(coveredFraction: 1, at: 0.099))
        precondition(onboarding.receive(coveredFraction: 1, at: 0.1))
        precondition(!onboarding.receive(coveredFraction: 1, at: 1), "Holding a cover must not repeat the reaction")
        var interrupted = CameraCoverageRule(holdDuration: 0.5)
        precondition(!interrupted.receive(coveredFraction: 1, at: 0))
        precondition(!interrupted.receive(coveredFraction: 0.8, at: 0.4))
        precondition(!interrupted.receive(coveredFraction: 1, at: 0.5))
        precondition(!interrupted.receive(coveredFraction: 1, at: 0.9))
        precondition(interrupted.receive(coveredFraction: 1, at: 1))
        checkForgivingCoverage()
        checkPixels()
        print("PASS: camera coverage, exposure flicker, rearming, capture gaps, and synthetic BGRA frames")
    }
    static func checkForgivingCoverage() {
        var rule = CameraCoverageRule(holdDuration: 0.1, sensitivity: .onboarding)
        precondition(!rule.receive(coveredFraction: 0.70, at: 0), "Partial coverage alone must not start a hold")
        precondition(!rule.receive(coveredFraction: 0.76, at: 0.1))
        precondition(!rule.receive(coveredFraction: 0.63, at: 0.15))
        precondition(rule.receive(coveredFraction: 0.65, at: 0.21), "Exposure drift should not reset a started hold")
        precondition(!rule.receive(coveredFraction: 1, at: 0.3), "One reaction per cover")
        for time in stride(from: 0.4, through: 1.0, by: 0.1) {
            precondition(!rule.receive(coveredFraction: 0.1, at: time))
        }
        precondition(!rule.receive(coveredFraction: 0.8, at: 1.1))
        precondition(rule.receive(coveredFraction: 0.8, at: 1.21), "Uncovering rearms the detector")

        var flicker = CameraCoverageRule(holdDuration: 0.1, sensitivity: .onboarding)
        precondition(!flicker.receive(coveredFraction: 0.8, at: 0))
        precondition(!flicker.receive(coveredFraction: 0.3, at: 0.04))
        precondition(!flicker.receive(coveredFraction: 0.8, at: 0.10), "A light leak does not count toward the hold")
        precondition(flicker.receive(coveredFraction: 0.8, at: 0.17), "A brief leak preserves earlier progress")

        var interrupted = CameraCoverageRule(holdDuration: 0.1, sensitivity: .onboarding)
        precondition(!interrupted.receive(coveredFraction: 0.8, at: 0))
        precondition(!interrupted.receive(coveredFraction: 0.2, at: 0.04))
        precondition(!interrupted.receive(coveredFraction: 0.2, at: 0.18))
        precondition(!interrupted.receive(coveredFraction: 0.8, at: 0.20))
        precondition(!interrupted.receive(coveredFraction: 0.8, at: 0.25))
        precondition(interrupted.receive(coveredFraction: 0.8, at: 0.31))

        var stalled = CameraCoverageRule(holdDuration: 0.1, sensitivity: .onboarding)
        precondition(!stalled.receive(coveredFraction: 0.8, at: 0))
        precondition(!stalled.receive(coveredFraction: 0.8, at: 2), "A capture stall is not a continuous cover")
        precondition(!stalled.receive(coveredFraction: .nan, at: 2.05))
        precondition(!stalled.receive(coveredFraction: 0.8, at: 2.1))
        precondition(stalled.receive(coveredFraction: 0.8, at: 2.21))
    }

    static func checkPixels() {
        // Exercise the production pixel sampler, including BGRA order and row padding.
        func frame(_ color: (Int, Int) -> (UInt8, UInt8, UInt8),
                   sensitivity: CameraCoverageSensitivity) -> Double {
            let width = 80, height = 80, stride = 80 * 4 + 16
            var pixels = [UInt8](repeating: 0, count: stride * height)
            for y in 0..<height {
                for x in 0..<width {
                    let (r, g, b) = color(x, y)
                    let offset = y * stride + x * 4
                    pixels[offset] = b
                    pixels[offset + 1] = g
                    pixels[offset + 2] = r
                    pixels[offset + 3] = 255
                }
            }
            return pixels.withUnsafeBufferPointer {
                CameraCoverageEstimator.coveredFraction(bgra: $0, width: width, height: height,
                                                        bytesPerRow: stride, sensitivity: sensitivity)
            }
        }
        precondition(frame({ _, _ in (10, 10, 10) }, sensitivity: .standard) == 1)
        precondition(frame({ _, _ in (180, 140, 115) }, sensitivity: .standard) == 0)
        precondition(frame({ _, _ in (180, 140, 115) }, sensitivity: .onboarding) == 1,
                     "Softly lit skin can cover a lens without becoming black or saturated red")
        precondition(frame({ x, _ in x < 60 ? (180, 140, 115) : (240, 240, 240) },
                           sensitivity: .onboarding) == 0.75, "Edge light leakage remains detectable")
        precondition(frame({ _, _ in (200, 200, 200) }, sensitivity: .onboarding) == 0)
        precondition(frame({ _, _ in (80, 120, 200) }, sensitivity: .onboarding) == 0)
        precondition(frame({ x, y in (x + y).isMultiple(of: 2) ? (100, 70, 55) : (240, 200, 150) },
                           sensitivity: .onboarding) == 0, "A detailed warm scene is not a blurred cover")
    }
}
