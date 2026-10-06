import SwiftUI

struct OSOARContainerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isGalleryPresented = false

    var body: some View {
        PetCamView(
            onHomeTapped: dismiss.callAsFunction,
            onGalleryTapped: {
                isGalleryPresented = true
            }
        )
        .fullScreenCover(isPresented: $isGalleryPresented) {
            GalleryView()
        }
    }
}
