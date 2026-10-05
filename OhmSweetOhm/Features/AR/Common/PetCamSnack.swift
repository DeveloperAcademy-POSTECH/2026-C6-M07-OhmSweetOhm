import CoreGraphics

enum PetCamSnack: String, CaseIterable, Identifiable {
    case carrot
    case apple
    case cucumber
    case banana
    case greens

    var id: Self { self }

    static let menuOffsets: [CGSize] = [
        CGSize(width: 0, height: -120),
        CGSize(width: -92, height: -56),
        CGSize(width: -96, height: 60),
        CGSize(width: 0, height: 116)
    ]

    var name: String {
        switch self {
        case .carrot: "당근"
        case .apple: "사과"
        case .cucumber: "오이"
        case .banana: "바나나"
        case .greens: "채소"
        }
    }

    var assetName: String {
        switch self {
        case .carrot: "SnackCarrot"
        case .apple: "SnackApple"
        case .cucumber: "SnackCucumber"
        case .banana: "SnackBanana"
        case .greens: "SnackGreens"
        }
    }
}
