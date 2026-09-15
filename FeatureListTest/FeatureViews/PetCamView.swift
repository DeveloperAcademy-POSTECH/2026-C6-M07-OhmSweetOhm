import SwiftUI

struct PetCamView: View {
    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            Text("3. 펫캠 (홈캠)")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(32)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
