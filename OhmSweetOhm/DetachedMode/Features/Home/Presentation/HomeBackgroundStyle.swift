import SwiftUI

/// Both approved backgrounds use the same camera and shelf coordinates.
enum HomeBackgroundStyle: String {
    case orange, skyWall
    var asset: String { self == .orange ? "HomeBackground" : "HomeSkyWallBackground" }
    var sky: Color { self == .orange ? Color(red: 0.99, green: 0.60, blue: 0.31) : Color(red: 0.71, green: 0.87, blue: 0.98) }
    var orbDiameter: CGFloat { 106 }
    var characterOffsetY: CGFloat { 0 }
    var cabinetFrame: CGRect { CGRect(x: 15, y: 1120, width: 340, height: 330) }
    func shelfCenter(_ index: Int) -> CGPoint {
        CGPoint(x: 134 + CGFloat(index % 2) * 120, y: index < 2 ? 1218 : 1338)
    }
}
