import Foundation

nonisolated enum OSOHayStackLayout {
    static func position(index: Int, baleSize: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(
            (Float(index % 2) - 0.5) * baleSize.x * 1.03,
            Float((index / 2) % 3) * baleSize.y * 1.015,
            Float(index / 6) * baleSize.z * 1.03)
    }

    static func bounds(quantity: Int, baleSize: SIMD3<Float>) -> (min: SIMD3<Float>, max: SIMD3<Float>)? {
        guard quantity > 0 else { return nil }
        var minimum = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maximum = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        for index in 0..<quantity {
            let position = position(index: index, baleSize: baleSize)
            let low = position - SIMD3(baleSize.x / 2, 0, baleSize.z / 2)
            let high = position + SIMD3(baleSize.x / 2, baleSize.y, baleSize.z / 2)
            for axis in 0..<3 {
                minimum[axis] = min(minimum[axis], low[axis])
                maximum[axis] = max(maximum[axis], high[axis])
            }
        }
        return (minimum, maximum)
    }
}
