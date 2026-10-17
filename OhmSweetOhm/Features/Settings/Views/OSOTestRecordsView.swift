import SwiftUI
import UniformTypeIdentifiers

struct OSOTestLogDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(data: configuration.file.regularFileContents ?? Data(), encoding: .utf8) ?? ""
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct OSOTestRecordsView: View {
    @ObservedObject private var store = OSOTestEventStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var isExporting = false
    @State private var document = OSOTestLogDocument(text: "")
    @State private var exportError: String?
    var body: some View {
        NavigationStack {
            List {
                LabeledContent("저장된 활동", value: "\(store.events.count)개")
                Text("교감·산책·훈련·오류 기록을 이 기기에 저장해요. 음성 내용과 녹음은 포함하지 않아요. 내보낸 파일은 유저테스트 담당자에게 전달할 수 있어요.")
                Button("기록 CSV 내보내기") {
                    document = OSOTestLogDocument(text: store.csv)
                    isExporting = true
                }
                if let exportError { Text(exportError).foregroundStyle(.red) }
            }
            .navigationTitle("테스트 기록")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
            .fileExporter(isPresented: $isExporting, document: document, contentType: .commaSeparatedText,
                          defaultFilename: "OhmSweetOhm-test-records") { result in
                if case .failure = result { exportError = "저장하지 못했어요. 다시 내보내 주세요." }
                else { exportError = nil }
            }
        }
    }
}
