import Foundation

/// Changes sampling cadence, never eye geometry, textures, lighting or gesture rules.
nonisolated struct InteractionWorkloadBudget: Equatable {
    let captureFPS: Int32
    let trackingFPS: Double
    let searchingFPS: Double
    let gazeFPS: Float

    init(thermal: ProcessInfo.ThermalState, lowPower: Bool, cameraUnderPressure: Bool = false) {
        switch thermal {
        case .critical:
            // Fist tracking rejects gaps over 150 ms. Keep gesture samples above
            // that floor even when decorative gaze updates need a larger backoff.
            captureFPS = 10; trackingFPS = 10; searchingFPS = 2; gazeFPS = 15
        case .serious:
            captureFPS = 10; trackingFPS = 10; searchingFPS = 3; gazeFPS = 30
        default:
            if lowPower || cameraUnderPressure {
                captureFPS = 15; trackingFPS = 10; searchingFPS = 3; gazeFPS = 30
            } else {
                // Vision already consumes at most 15 FPS. Avoid capturing and
                // rotating a second frame for every frame we actually analyze.
                captureFPS = 15; trackingFPS = 15; searchingFPS = 5; gazeFPS = 60
            }
        }
    }
}
