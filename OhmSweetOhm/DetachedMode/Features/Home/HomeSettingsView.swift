import SwiftUI

struct HomeSettingsView: View {
    var onDebugAttachedMode: () -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var connectionManager: DeviceConnectionManager
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @State private var draftName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("양파카 이름") {
                    TextField(AppPreferences.defaultPetName, text: $draftName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { saveName() }
                }

                Section {
                    NavigationLink("기기 연결") {
                        ConnectionView(manager: connectionManager)
                    }
                }

#if DEBUG
                Section("디버깅") {
                    Button("가로 화면으로 돌리기", systemImage: "rotate.right") {
                        saveName()
                        onDebugAttachedMode()
                        dismiss()
                    }
                    .accessibilityIdentifier("debug-open-attached-mode")
                }
#endif
            }
            .navigationTitle("설정")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") {
                        saveName()
                        dismiss()
                    }
                }
            }
        }
        .onAppear { draftName = AppPreferences.normalizedPetName(petName) }
        .onDisappear { saveName() }
    }

    private func saveName() {
        petName = AppPreferences.normalizedPetName(draftName)
    }
}
