#if PHOTO_QR_AUTO_UPLOAD
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

struct PhotoQRSettingsView: View {
    @ObservedObject private var uploader = PhotoQRUploadService.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var operatorLink = ""
    @State private var isConnecting = false
    @State private var selectedReceipt: PhotoQRUploadService.Receipt?
    @State private var connectionFeedback: String?
    @State private var connectionSucceeded = false
    @FocusState private var isOperatorLinkFocused: Bool

    var body: some View {
        Form {
            Section {
                SecureField("촬영자용 링크 또는 코드 붙여넣기", text: $operatorLink)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("photoQROperatorLink")
                    .focused($isOperatorLinkFocused)
                    .submitLabel(.go)
                    .onSubmit { connect() }
                Button(isConnecting ? "연결 확인 중…" : uploader.isConfigured ? "연결 코드 변경" : "연결하고 자동 업로드 켜기") {
                    connect()
                }
                .disabled(operatorLink.isEmpty || isConnecting || uploader.isUploading)
                .accessibilityIdentifier("connectPhotoQR")
                if isConnecting {
                    ProgressView("사진관 연결 확인 중…")
                        .accessibilityIdentifier("photoQRConnecting")
                } else if let feedback = connectionFeedback {
                    Label(feedback, systemImage: connectionSucceeded ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(connectionSucceeded ? Color.green : Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("photoQRConnectionFeedback")
                }
                if uploader.isConfigured {
                    LabeledContent("사진관 연결", value: "연결됨")
                        .foregroundStyle(.secondary)
                }
            } header: { Text("사진관 연결") } footer: {
                Text("채팅의 ‘촬영자용 링크’를 길게 눌러 링크를 복사해 주세요. 사이트를 연 뒤 주소창에서 복사하면 촬영자 코드가 빠질 수 있어요. 촬영자 코드만 붙여 넣어도 돼요.")
            }
            Section {
                Toggle("촬영 후 기억 카드 자동 업로드", isOn: Binding(
                    get: { uploader.isEnabled }, set: { uploader.setEnabled($0) }))
                    .disabled(!uploader.isConfigured || isConnecting)
                    .accessibilityIdentifier("photoQRAutoUploadToggle")
                LabeledContent("전송 대기", value: "\(uploader.pendingCount)장")
                Text(uploader.status).font(.footnote).foregroundStyle(.secondary)
                if let error = uploader.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
                Button(uploader.isUploading ? "전송 중…" : "대기 카드 다시 전송") {
                    Task { await uploader.resume() }
                }
                .disabled(!uploader.isEnabled || uploader.isUploading || uploader.pendingCount == 0)
            } header: { Text("자동 전송") } footer: {
                Text("켠 뒤 새로 촬영한 사진만 양파카 기억 카드로 만들어 외부 사진관에 올려요. QR·링크를 아는 사람은 카드를 볼 수 있어요. 인터넷이 끊기면 최대 20장을 보관하고, 앱이 열려 있을 때 다시 전송해요. 24시간이 지난 대기 카드는 전송하지 않아요.")
            }
            if !uploader.receipts.isEmpty {
                Section("최근 전달한 기억 카드") {
                    ForEach(uploader.receipts) { receipt in
                        Button { selectedReceipt = receipt } label: {
                            HStack {
                                Image(systemName: "qrcode")
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(receipt.created.formatted(date: .abbreviated, time: .shortened))
                                    Text("QR 보여 주기 · \(receipt.expires.formatted(date: .omitted, time: .shortened))까지")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                        }
                    }
                }
            }
            Section {
                Text("무료 운영 보호가 켜져 있어요.")
                Text("2026년 12월 29일 오전 9시부터 자동 업로드를 중지해요. 사이트의 월 1,000장·동시 보관 300장 한도에도 동일하게 제한돼요.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("사진관 자동 전송")
        .tint(Palette.orange)
        .task { await uploader.resume() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await uploader.resume() } }
        }
        .sheet(item: $selectedReceipt) { receipt in PhotoQRReceiptView(receipt: receipt) }
    }
    private func connect() {
        guard !isConnecting, !operatorLink.isEmpty, !uploader.isUploading else { return }
        isOperatorLinkFocused = false
        isConnecting = true
        connectionFeedback = nil
        let input = operatorLink
        Task {
            let connected = await uploader.connect(input)
            connectionSucceeded = connected
            connectionFeedback = connected
                ? "연결 완료! 다음 촬영부터 기억 카드를 자동으로 올려요."
                : uploader.errorMessage ?? "연결하지 못했어요. 다시 시도해 주세요."
            if connected { operatorLink = "" }
            isConnecting = false
        }
    }
}

struct PhotoQRReceiptView: View {
    let receipt: PhotoQRUploadService.Receipt
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("오늘의 기억을 건네세요")
                        .font(.jua(size: 28)).foregroundStyle(Palette.orange)
                    if let qrImage {
                        Image(uiImage: qrImage).interpolation(.none).resizable().scaledToFit()
                            .frame(maxWidth: 300).padding(16).background(.white, in: RoundedRectangle(cornerRadius: 22))
                            .accessibilityLabel("기억 카드 다운로드 QR 코드")
                    }
                    Text("상대방 아이폰 카메라로 스캔하면\n기억 카드를 바로 받을 수 있어요.")
                        .multilineTextAlignment(.center)
                    Text("\(receipt.expires.formatted(date: .abbreviated, time: .shortened))에 링크가 만료돼요.")
                        .font(.footnote).foregroundStyle(.secondary)
                    ShareLink("사진 링크 공유", item: receipt.url)
                        .buttonStyle(.borderedProminent).tint(Palette.orange)
                    Link("받는 화면 열기", destination: receipt.url)
                }.padding(24).frame(maxWidth: .infinity)
            }
            .background(Palette.cream)
            .navigationTitle("양파카 사진관")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } } }
        }
    }
    private var qrImage: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(receipt.url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let expanded = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let image = CIContext().createCGImage(expanded, from: expanded.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}
#endif
