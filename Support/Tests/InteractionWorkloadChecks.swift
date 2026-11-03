import Foundation

@main
struct InteractionWorkloadChecks {
    static func main() {
        let normal = InteractionWorkloadBudget(thermal: .nominal, lowPower: false)
        precondition(normal.captureFPS == 15 && normal.trackingFPS == 15 && normal.gazeFPS == 60)
        for thermal in [ProcessInfo.ThermalState.nominal, .fair, .serious, .critical] {
            for lowPower in [false, true] {
                for pressure in [false, true] {
                    let budget = InteractionWorkloadBudget(thermal: thermal, lowPower: lowPower, cameraUnderPressure: pressure)
                    precondition(budget.trackingFPS <= Double(budget.captureFPS))
                    precondition(budget.searchingFPS <= budget.trackingFPS)
                    precondition(budget.captureFPS > 0 && budget.gazeFPS >= 15)
                    if thermal == .serious || thermal == .critical || lowPower || pressure {
                        precondition(budget.captureFPS <= 15 && budget.trackingFPS <= 10 && budget.gazeFPS <= 30)
                    }
                }
            }
        }
        print("PASS: unchanged normal tracking cadence, bounded gaze, thermal/low-power/camera-pressure backoff")
    }
}
