import SwiftUI

struct HomeSettingsView: View {
    var onDebugAttachedMode: () -> Void
    var onReset: () -> Bool = { false }
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var connectionManager: DeviceConnectionManager
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName
    @State private var draftName = ""
    @State private var isResetting = false
    @State private var showsResetError = false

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

                Section {
                    Button("초기화", role: .destructive) {
                        isResetting = true
                        if !onReset() {
                            isResetting = false
                            showsResetError = true
                        }
                    }
                    .accessibilityIdentifier("settings-reset-app")
                } footer: {
                    Text("이름, 간식과 기록, 온보딩 진행 상태 및 기기 연결을 초기화하고 스플래시부터 다시 시작해요.")
                }

#if DEBUG
                // Temporary development shortcut; remove this section after device testing.
                Section("디버깅") {
                    NavigationLink {
                        YangpacaObservationTestView()
                    } label: {
                        Label("양파카 관찰 일지 테스트", systemImage: "book.closed")
                    }
                    .accessibilityIdentifier("debug-open-observation-diary")

                    Button("가로모드로 돌리기", systemImage: "rotate.right") {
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
        .onDisappear { if !isResetting { saveName() } }
        .alert("초기화하지 못했어요", isPresented: $showsResetError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("저장 공간을 확인하고 다시 시도해 주세요. 기존 기록은 유지돼요.")
        }
    }

    private func saveName() {
        petName = AppPreferences.normalizedPetName(draftName)
    }
}
