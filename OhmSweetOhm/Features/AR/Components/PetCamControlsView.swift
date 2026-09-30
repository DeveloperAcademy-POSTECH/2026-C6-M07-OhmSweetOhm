import SwiftUI

struct PetCamControlsView: View {
    let isWalkModeActive: Bool
    let isListening: Bool
    let onHomeTapped: () -> Void
    let onWalkEndTapped: () -> Void
    let onBeginPushToTalk: () -> Void
    let onEndPushToTalk: () -> Void

    var body: some View {
        VStack {
            HStack {
                if isWalkModeActive {
                    walkModeTopControls
                } else {
                    defaultTopControls
                }
            }

            Spacer()

            HStack {
                Spacer()

                VStack(spacing: 16) {
                    carrotButton
                    microphoneButton
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }

    private var defaultTopControls: some View {
        Group {
            VStack(spacing: 16) {
                circularButton(
                    systemName: "house.fill",
                    accessibilityLabel: "홈으로 돌아가기",
                    action: onHomeTapped
                )

                circularButton(
                    systemName: "pawprint.fill",
                    accessibilityLabel: "훈련북",
                    action: {}
                )
            }

            Spacer()
        }
    }

    private var walkModeTopControls: some View {
        Group {
            VStack(spacing: 16) {
                circularButton(
                    systemName: "xmark",
                    accessibilityLabel: "산책 모드 종료",
                    action: onWalkEndTapped
                )

                circularTextButton(
                    title: "2D",
                    accessibilityLabel: "2D 보기",
                    action: {}
                )
            }

            Spacer()

            circularButton(
                systemName: "questionmark",
                accessibilityLabel: "산책 도움말",
                foreground: OSOColors.Orange.deeper,
                action: {}
            )
        }
    }

    private func circularButton(
        systemName: String,
        accessibilityLabel: String,
        foreground: Color = Color.secondary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }

    private func circularTextButton(
        title: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.secondary)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.78), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }

    private var carrotButton: some View {
        Button(action: {}) {
            Image(systemName: "carrot.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 74, height: 74)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.9), lineWidth: 1)
                }
                .shadow(color: .orange.opacity(0.30), radius: 14, y: 5)
        }
        .buttonStyle(.plain)
        .frame(width: 74, height: 74)
        .contentShape(Circle())
        .accessibilityLabel("간식")
    }

    private var microphoneButton: some View {
        VStack(spacing: 0) {
            Image(systemName: "mic.fill")
                .font(.system(size: 35, weight: .medium))
                .foregroundStyle(OSOColors.Orange.main)
                .frame(width: 74, height: 74)
                .background(OSOColors.Background.icon, in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.9), lineWidth: 1.5)
                }
                .shadow(
                    color: OSOColors.Orange.main.opacity(
                        isListening ? 0.58 : 0.30
                    ),
                    radius: isListening ? 20 : 14,
                    y: 5
                )
                .scaleEffect(isListening ? 0.96 : 1)
        }
        .frame(width: 90, height: 90)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    onBeginPushToTalk()
                }
                .onEnded { _ in
                    onEndPushToTalk()
                }
        )
        .accessibilityElement()
        .accessibilityLabel("음성 인식 마이크")
        .accessibilityHint("누르고 있는 동안 음성을 인식합니다")
    }
}
