import SwiftUI

struct WalkView: View {
    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text("6. 산책")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
