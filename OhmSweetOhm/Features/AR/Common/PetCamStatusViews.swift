import SwiftUI
import UIKit

struct PetCamTranscriptView: View {
    let text: String

    var body: some View {
        Group {
            if !text.isEmpty {
                Text(text)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(OSOColors.Text.secondary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(height: 90, alignment: .center)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: text)
    }
}

enum PetCamMicrophonePressNotification {
    static let began = Notification.Name("PetCamMicrophonePressBegan")
    static let ended = Notification.Name("PetCamMicrophonePressEnded")
}

struct PetCamListeningGradientView: UIViewRepresentable {
    let isActive: Bool

    func makeUIView(context: Context) -> PetCamListeningGradientUIView {
        let view = PetCamListeningGradientUIView()
        view.setActive(isActive)
        return view
    }

    func updateUIView(
        _ uiView: PetCamListeningGradientUIView,
        context: Context
    ) {
        uiView.setActive(isActive)
    }
}

final class PetCamListeningGradientUIView: UIView {
    private let gradientLayer = CAGradientLayer()
    private var observers: [NSObjectProtocol] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear

        gradientLayer.colors = [
            UIColor(red: 250 / 255, green: 196 / 255, blue: 145 / 255, alpha: 0).cgColor,
            UIColor(red: 250 / 255, green: 196 / 255, blue: 145 / 255, alpha: 0.16).cgColor,
            UIColor(red: 245 / 255, green: 187 / 255, blue: 132 / 255, alpha: 0.48).cgColor,
            UIColor(red: 238 / 255, green: 177 / 255, blue: 119 / 255, alpha: 1).cgColor
        ]
        gradientLayer.locations = [0, 0.32, 0.68, 1]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        gradientLayer.opacity = 0
        layer.addSublayer(gradientLayer)

        observers = [
            NotificationCenter.default.addObserver(
                forName: PetCamMicrophonePressNotification.began,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.setActive(true)
            },
            NotificationCenter.default.addObserver(
                forName: PetCamMicrophonePressNotification.ended,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.setActive(false)
            }
        ]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = CGRect(
            x: 0,
            y: max(0, bounds.height - 170),
            width: bounds.width,
            height: 170
        )
    }

    func setActive(_ isActive: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.opacity = isActive ? 1 : 0
        CATransaction.commit()
    }
}
