import SwiftUI

struct PetCamWalkStartOverlay: View {
    let onStartTapped: () -> Void
    let onDismissTapped: () -> Void

    var body: some View {
        PetCamModalBackdrop {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    Text("산책을 시작할까요?")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.top, 70)

                    Spacer(minLength: 20)

                    VStack(spacing: 10) {
                        PetCamModalButton(
                            title: "레츠 고고링",
                            background: OSOColors.Character.face,
                            action: onStartTapped
                        )

                        PetCamModalButton(
                            title: "아니, 지금은 쉴래",
                            background: OSOColors.Orange.light,
                            action: onDismissTapped
                        )
                    }
                    .padding(.bottom, 32)
                }

                Button(action: onDismissTapped) {
                    Image(systemName: "xmark")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
                .padding(.trailing, 14)
                .accessibilityLabel("산책 알림 닫기")
            }
            .frame(width: 336, height: 292)
            .petCamModalCard(cornerRadius: 40)
        }
    }
}

struct PetCamWalkEndOverlay: View {
    let onFinishTapped: () -> Void
    let onContinueTapped: () -> Void

    var body: some View {
        PetCamModalBackdrop {
            VStack(spacing: 0) {
                Text("산책을 끝낼까요?")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 50)

                Spacer(minLength: 20)

                VStack(spacing: 10) {
                    PetCamModalButton(
                        title: "이제 산책은 그만",
                        background: OSOColors.Character.face,
                        action: onFinishTapped
                    )

                    PetCamModalButton(
                        title: "산책 더 할까?",
                        background: OSOColors.Orange.tint.opacity(0.25),
                        action: onContinueTapped
                    )
                }
                .padding(.bottom, 32)
            }
            .frame(width: 336, height: 347)
            .petCamModalCard(cornerRadius: 35)
        }
    }
}

struct PetCamWalkResultOverlay: View {
    let result: OSOWalkResult
    let onReturnToARTapped: () -> Void

    var body: some View {
        PetCamModalBackdrop {
            VStack(alignment: .leading, spacing: 0) {
                Text("이번 산책으로\n양파카가 재료를 모았어요")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 34)
                    .padding(.top, 46)

                Text("산책 시간 \(result.formattedDuration)")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 34)
                    .padding(.top, 8)

                materialCollection
                    .padding(.top, 45)

                Spacer(minLength: 20)

                VStack(spacing: 10) {
                    PetCamModalButton(
                        title: "양파카의 재료 창고가기",
                        background: OSOColors.Character.face,
                        action: {}
                    )

                    PetCamModalButton(
                        title: "AR로 돌아가기",
                        background: OSOColors.Orange.tint.opacity(0.25),
                        action: onReturnToARTapped
                    )
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 20)
            }
            .frame(
                width: 336,
                height: result.materials.count == 4 ? 601 : 483,
                alignment: .topLeading
            )
            .petCamModalCard(cornerRadius: 35)
        }
    }

    @ViewBuilder
    private var materialCollection: some View {
        if result.materials.count == 4 {
            LazyVGrid(
                columns: [
                    GridItem(.fixed(96), spacing: 12),
                    GridItem(.fixed(96), spacing: 12)
                ],
                spacing: 18
            ) {
                materialItems
            }
            .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 0) {
                materialItems
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var materialItems: some View {
        ForEach(result.materials) { item in
            VStack(spacing: 8) {
                Circle()
                    .fill(OSOColors.Background.icon)
                    .frame(width: 72, height: 72)

                Text(item.material.collectionLabel(amount: item.amount))
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 96)
        }
    }
}

private struct PetCamModalBackdrop<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.70)
                .ignoresSafeArea()
                .onTapGesture {}

            content()
                .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }
}

private struct PetCamModalButton: View {
    let title: String
    let background: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 289, height: 56)
                .background(
                    background,
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                )
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    func petCamModalCard(cornerRadius: CGFloat) -> some View {
        background {
            LinearGradient(
                colors: [
                    OSOColors.Gradient.start,
                    OSOColors.Gradient.end
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .clipShape(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }
}
