import SwiftUI

struct GalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(OSOAppPreferences.galleryGuidebookSeenKey) private var hasSeenGuidebook = false
    @State private var isHelpPresented = false

    var body: some View {
        ZStack {
            GalleryWorldView()

            GalleryHUDView(
                inventoryStore: OSOMaterialInventoryStore.shared,
                onBack: dismiss.callAsFunction,
                onHelp: presentHelp
            )

            if isHelpPresented {
                GalleryGuideOverlay(onClose: dismissHelp)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !hasSeenGuidebook { presentHelp() }
        }
    }

    private func presentHelp() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isHelpPresented = true
        }
    }

    private func dismissHelp() {
        hasSeenGuidebook = true
        withAnimation(.easeInOut(duration: 0.2)) {
            isHelpPresented = false
        }
    }
}

#Preview {
    NavigationStack {
        GalleryView()
    }
}
