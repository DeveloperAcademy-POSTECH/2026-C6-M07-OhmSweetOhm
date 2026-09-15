import SwiftUI

struct WelcomeHomeView: View {
    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text("5. 주인 반겨주기 (앱 실행)")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
