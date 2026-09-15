import SwiftUI

struct CheckOnMeView: View {
    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text("4. 잠깐 봐줘 (앱 인텐트)")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
