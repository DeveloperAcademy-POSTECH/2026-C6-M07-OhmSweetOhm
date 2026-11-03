import Foundation

@main struct GardenAnimationBudgetChecks {
    static func main() {
        for frequency in [60, 120] {
            for (thermal, lowPower, expected): (ProcessInfo.ThermalState, Bool, Int) in [
                (.nominal, false, 30), (.fair, false, 30),
                (.serious, false, 15), (.nominal, true, 15), (.critical, false, 0)
            ] {
                var clock = GardenAnimationBudget()
                var updates = 0
                var elapsed: Float = 0
                for _ in 0..<frequency {
                    if let delta = clock.consume(delta: 1 / Float(frequency), thermal: thermal, lowPower: lowPower) {
                        updates += 1
                        elapsed += delta
                    }
                }
                precondition(updates == expected, "Unexpected update cadence")
                if expected > 0 { precondition(abs(elapsed - 1) < 0.001, "Budgeting must preserve movement speed") }
            }
        }
        var clock = GardenAnimationBudget()
        _ = clock.consume(delta: 1 / 60, thermal: .nominal, lowPower: false)
        clock.reset()
        precondition(clock.consume(delta: 1 / 60, thermal: .nominal, lowPower: false) == nil)
        precondition(clock.consume(delta: .nan, thermal: .nominal, lowPower: false) == nil)
        print("PASS: normal/thermal/low-power budgets preserve time at 60/120 Hz and pause at critical")
    }
}
