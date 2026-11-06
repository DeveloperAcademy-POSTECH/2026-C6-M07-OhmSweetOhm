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
        print("Camera coverage checks passed")
    }
}
