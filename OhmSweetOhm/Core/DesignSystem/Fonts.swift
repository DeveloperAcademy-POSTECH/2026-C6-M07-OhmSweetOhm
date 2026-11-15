import CoreText
import SwiftUI

enum Fonts {
    private static let registerEvidenceFont: Void = {
        guard let url = Bundle.main.url(forResource: "BMKkubulim", withExtension: "otf") else {
            assertionFailure("Missing bundled BMKkubulim.otf")
            return
        }
        // Process registration also works in previews; Swift initializes this once.
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    static func evidence(size: CGFloat) -> Font {
        _ = registerEvidenceFont
        return .custom("BMkkubulim-Regular", size: size, relativeTo: .body)
    }
}
