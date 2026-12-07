import SwiftUI

/// Layout coordinates for the home background.
enum HomeBackgroundStyle: String {
    case skyWall
    #if NIGHTTIME
    var asset: String { "HomeNightBackground" }
    var sky: Color { Color(red: 1.0, green: 0.624, blue: 0.318) }
    #else
    var asset: String { "HomeSkyWallBackground" }
    var sky: Color { Color(red: 0.71, green: 0.87, blue: 0.98) }
    #endif
    var characterOffsetY: CGFloat { 0 }
    var cabinetFrame: CGRect { CGRect(x: 15, y: 1120, width: 340, height: 330) }
    func shelfCenter(_ index: Int) -> CGPoint {
        CGPoint(x: 134 + CGFloat(index % 2) * 120, y: index < 2 ? 1218 : 1338)
    }
}
