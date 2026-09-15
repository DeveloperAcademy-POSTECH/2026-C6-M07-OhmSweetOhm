import SwiftUI

struct RelationshipView: View {
    @EnvironmentObject private var store: AffinityStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var petResponse = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 16)
            Button {
                store.record(.petTouched)
                withAnimation(reduceMotion ? nil : .spring(duration: 0.25)) { petResponse = true }
            } label: {
                RelationshipPetView()
                    .frame(maxWidth: 360)
                    .frame(height: 300)
                    .allowsHitTesting(false)
                    .scaleEffect(petResponse ? 1.04 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("양 쓰다듬기")
            .task(id: petResponse) {
                guard petResponse else { return }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { petResponse = false }
            }
            Text("살며시 쓰다듬어 주세요.").foregroundStyle(.secondary)
            NavigationLink("우리의 별자리 보기") { ConstellationView() }
            if let error = store.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.red)
                Button("저장된 기억 다시 불러오기") { store.reload() }
            }
            Spacer(minLength: 16)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .toolbar { ToolbarItem(placement: .topBarTrailing) { AffinityDebugControls() } }
        #endif
    }
}
