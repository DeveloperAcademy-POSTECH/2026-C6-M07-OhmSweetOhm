#if DEBUG
import SwiftUI

struct AffinityDebugControls: View {
    @EnvironmentObject private var store: AffinityStore
    @State private var confirmReset = false

    var body: some View {
        Menu {
            Section("이벤트 생성 · 개발 전용") {
                ForEach(AffinityEventType.allCases, id: \.self) { type in
                    Button(type.title) { store.generateInteraction(type) }
                }
            }
            Section("별 추가 · 정확한 개수는 초기화 후 확인") {
                ForEach([1, 5, 10, 30], id: \.self) { count in
                    Button("\(count)개 추가") { store.generateStars(count) }
                }
            }
            Button("별자리 초기화", role: .destructive) { confirmReset = true }
        } label: {
            Label("DEBUG", systemImage: "hammer")
        }
        .confirmationDialog("저장된 별과 기억을 모두 지울까요?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("모두 지우기", role: .destructive) { store.reset() }
            Button("취소", role: .cancel) { }
        }
    }
}
#endif
