import SwiftUI

struct FeatureItem: Identifiable {
    let id: Int
    let title: String

    var numberedTitle: String {
        "\(id). \(title)"
    }
}

struct ContentView: View {
    private let features = [
        FeatureItem(id: 1, title: "훈련 세 가지 목적과 훈련 방법"),
        FeatureItem(id: 2, title: "친밀도 표현 방법 (이렇게 보여주는 이유)"),
        FeatureItem(id: 3, title: "펫캠 (홈캠)"),
        FeatureItem(id: 4, title: "잠깐 봐줘 (앱 인텐트)"),
        FeatureItem(id: 5, title: "주인 반겨주기 (앱 실행)"),
        FeatureItem(id: 6, title: "산책")
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(features) { feature in
                        NavigationLink {
                            FeatureDetailView(feature: feature)
                        } label: {
                            FeatureGridItem(feature: feature)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("피처리스트 테스트")
        }
        .tint(.black)
    }
}

private struct FeatureGridItem: View {
    let feature: FeatureItem

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(feature.id)")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.black, in: Circle())

            Text(feature.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(feature.numberedTitle)
        .accessibilityHint("두 번 탭하여 기능 테스트 화면 열기")
    }
}

private struct FeatureDetailView: View {
    let feature: FeatureItem

    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text(feature.numberedTitle)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
