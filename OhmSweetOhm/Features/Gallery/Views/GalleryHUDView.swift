import SwiftUI

struct GalleryHUDView: View {
    @ObservedObject var inventoryStore: OSOMaterialInventoryStore

    let onBack: () -> Void
    let onHelp: () -> Void

    @State private var isMaterialInventoryExpanded = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                GalleryCircularButton(
                    systemName: "chevron.left",
                    accessibilityLabel: "홈으로 돌아가기",
                    action: onBack
                )

                Spacer()

                GalleryCircularButton(
                    systemName: "questionmark",
                    accessibilityLabel: "갤러리 도움말",
                    action: onHelp
                )
            }

            if isMaterialInventoryExpanded {
                expandedInventory
                    .transition(
                        .opacity.combined(
                            with: .scale(scale: 0.9, anchor: .leading)
                        )
                    )
            } else {
                HStack {
                    GalleryCircularButton(
                        systemName: "archivebox.fill",
                        accessibilityLabel: "현재 재료 펼치기",
                        action: {
                            setMaterialInventoryExpanded(true)
                        }
                    )

                    Spacer()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }

            Spacer()
        }
        .safeAreaPadding(.top, 12)
        .padding(.horizontal, 24)
    }

    private var expandedInventory: some View {
        HStack {
            Button {
                setMaterialInventoryExpanded(false)
            } label: {
                GalleryMaterialInventoryView(inventoryStore: inventoryStore)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("현재 재료 접기")
            .accessibilityHint("두 번 탭하면 원형 버튼으로 줄어듭니다.")

            Spacer()
        }
    }

    private func setMaterialInventoryExpanded(_ isExpanded: Bool) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            isMaterialInventoryExpanded = isExpanded
        }
    }
}

private struct GalleryCircularButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(OSOColors.Icon.accent)
                .frame(width: 44, height: 44)
                .background(OSOColors.Background.icon, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct GalleryMaterialInventoryView: View {
    @ObservedObject var inventoryStore: OSOMaterialInventoryStore

    private let materials: [OSOWalkMaterial] = [
        .sand,
        .water,
        .stone,
        .branch
    ]

    var body: some View {
        VStack(spacing: 16) {
            Text("현재 재료")
                .font(.system(size: 15, weight: .semibold))

            ForEach(materials) { material in
                GalleryMaterialRow(
                    material: material,
                    amount: inventoryStore.amount(for: material)
                )
            }
        }
        .foregroundStyle(OSOColors.Text.secondary)
        .padding(.vertical, 24)
        .frame(width: 95, height: 477)
        .background(
            OSOColors.Background.icon,
            in: RoundedRectangle(
                cornerRadius: 47.5,
                style: .continuous
            )
        )
    }
}

private struct GalleryMaterialRow: View {
    let material: OSOWalkMaterial
    let amount: Int

    var body: some View {
        VStack(spacing: 4) {
            Image(material.galleryAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: 58, height: 58)
                .accessibilityHidden(true)

            Text(material.collectionLabel(amount: amount))
                .font(.system(size: 13, weight: .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(material.collectionLabel(amount: amount))
    }
}

private extension OSOWalkMaterial {
    var galleryAssetName: String {
        switch self {
        case .sand:
            "sand"
        case .water:
            "water"
        case .stone:
            "rock"
        case .branch:
            "branch"
        }
    }
}
