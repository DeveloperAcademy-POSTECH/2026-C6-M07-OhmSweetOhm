import SwiftUI

struct RelationshipView: View {
    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text("2. 친밀도 표현 방법 (이렇게 보여주는 이유)")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
