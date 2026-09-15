import SwiftUI

struct TrainingView: View {
    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text("1. 훈련 세 가지 목적과 훈련 방법")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
