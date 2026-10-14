import SwiftUI

#if DEBUG
struct OSOEmotionValidationView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var presentationController: OSOEmotionPresentationController

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                ZStack {
                    Color.black
                    OSOAnimatedEyesView(
                        presentationController: presentationController
                    )
                }
                .aspectRatio(874 / 402, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Text("표시 중: \(presentationController.displayedEmotion.debugTitle)")
                    .font(.headline)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 108), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(OSOEmotion.allCases, id: \.rawValue) { emotion in
                        Button(emotion.debugTitle) {
                            presentationController.presentEmotion(emotion)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(
                            presentationController.displayedEmotion == emotion
                                ? .orange
                                : .gray
                        )
                    }
                }

                Text("모든 버튼은 production motion pipeline을 거쳐 재생 후 Idle로 복귀합니다.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Eye Emotion Validation")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

}

private extension OSOEmotion {
    var debugTitle: String {
        switch self {
        case .idle: "Idle"
        case .greeting: "Greeting"
        case .happy: "Happy"
        case .surprised: "Surprised"
        case .questioned: "Questioned"
        case .disappointed: "Disappointed"
        case .angry: "Angry"
        }
    }
}
#endif
