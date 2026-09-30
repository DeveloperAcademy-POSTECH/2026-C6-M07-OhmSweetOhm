import SwiftUI

struct OSOARContainerView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PetCamView {
            dismiss()
        }
    }
}
