import SwiftUI

struct GalleryGuideOverlay: View {
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black
                .opacity(0.70)
                .ignoresSafeArea()

            GalleryGuideCard(onClose: onClose)
        }
        .accessibilityAddTraits(.isModal)
    }
}

private struct GalleryGuideCard: View {
    let onClose: () -> Void

    private let materialItems = [
        GalleryGuideMaterial(assetName: "sand", name: "모래"),
        GalleryGuideMaterial(assetName: "water", name: "물"),
        GalleryGuideMaterial(assetName: "rock", name: "돌멩이"),
        GalleryGuideMaterial(assetName: "branch", name: "나뭇가지")
    ]

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(
                colors: [OSOColors.Gradient.start, OSOColors.Gradient.end],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            guideContent

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(OSOColors.Icon.onAccent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("갤러리 도움말 닫기")
            .padding(.top, 15)
            .padding(.trailing, 14)
        }
        .frame(width: 336, height: 607)
        .clipShape(RoundedRectangle(cornerRadius: 35, style: .continuous))
    }

    private var guideContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("양파카의\n모래성 만들기")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(OSOColors.Text.onColor)
                .padding(.bottom, 30)

            VStack(alignment: .leading, spacing: 18) {
                GalleryGuideDescriptionRow(
                    systemName: "archivebox.fill",
                    description: materialDescription
                )

                GalleryGuideDescriptionRow(
                    systemName: "figure.walk",
                    description: Text("산책을 나가면,\n스스로 4가지 재료를 모아요")
                        .foregroundColor(OSOColors.Text.onColor)
                )

                GalleryGuideDescriptionRow(
                    systemName: "calendar",
                    description: Text("한 달동안 모은\n재료로 모래성을 만들어요")
                        .foregroundColor(OSOColors.Text.onColor)
                )

                GalleryGuideDescriptionRow(
                    systemName: "backpack.fill",
                    description: Text("재료를 많이 모을수록\n더 멋진 모래성을 만들어요")
                        .foregroundColor(OSOColors.Text.onColor)
                )
            }

            Spacer(minLength: 16)

            HStack(spacing: 4) {
                ForEach(materialItems) { item in
                    GalleryGuideMaterialItem(item: item)
                }
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 50)
        .padding(.bottom, 24)
    }

    private var materialDescription: Text {
        Text("양파카는 ")
            .foregroundColor(OSOColors.Text.onColor)
        + Text("모래, 물, 돌멩이, 나뭇가지")
            .foregroundColor(OSOColors.Text.accent)
        + Text("를\n모아 모래성을 만들어요")
            .foregroundColor(OSOColors.Text.onColor)
    }
}

private struct GalleryGuideDescriptionRow: View {
    let systemName: String
    let description: Text

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(OSOColors.Icon.onAccent)
                .frame(width: 22, height: 24)
                .accessibilityHidden(true)

            description
                .font(.system(size: 17, weight: .regular))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct GalleryGuideMaterial: Identifiable {
    let assetName: String
    let name: String

    var id: String { assetName }
}

private struct GalleryGuideMaterialItem: View {
    let item: GalleryGuideMaterial

    var body: some View {
        VStack(spacing: 4) {
            Image(item.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: 52, height: 52)
                .accessibilityHidden(true)

            Text(item.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(OSOColors.Text.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
    }
}
