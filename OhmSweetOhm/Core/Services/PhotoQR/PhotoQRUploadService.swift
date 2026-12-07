#if PHOTO_QR_AUTO_UPLOAD
import Combine
import Foundation
import ImageIO
import Network
import Security
import UIKit
import UniformTypeIdentifiers

@MainActor
final class PhotoQRUploadService: ObservableObject {
    static let shared = PhotoQRUploadService()

    struct Receipt: Codable, Identifiable {
        let id: String
        let url: URL
        let expires: Date
        let created: Date
    }
    private struct Pending: Codable, Identifiable {
        let id: String
        let created: Date
    }
    private struct State: Codable {
        var pending: [Pending] = []
        var receipts: [Receipt] = []
    }
    private struct UploadResponse: Decodable {
        let id: String
        let url: URL
        let expires: Double
    }
    private struct ServerError: Decodable { let error: String }

    @Published private(set) var isEnabled = UserDefaults.standard.bool(forKey: "photoQR.autoUpload")
    @Published private(set) var isConfigured = false
    @Published private(set) var isUploading = false
    @Published private(set) var pendingCount = 0
    @Published private(set) var receipts: [Receipt] = []
    @Published private(set) var status = "사진관을 연결하면 촬영한 사진을 기억 카드로 자동 전달해요."
    @Published private(set) var errorMessage: String?

    private var state = State()
    private var preparing = Set<String>()
    private var generation = 0
    private var connectionGeneration = 0
    private var monitor: NWPathMonitor?
    private var retryTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard
    private let directory = URL.applicationSupportDirectory.appendingPathComponent("PhotoQROutbox", isDirectory: true)
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    private init() {
        isConfigured = (try? PhotoQRKeychain.read()) != nil
        do {
            let url = directory.appendingPathComponent("state.json")
            if FileManager.default.fileExists(atPath: url.path) {
                state = try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
            }
            refreshPublishedState()
        } catch { errorMessage = "사진 전송 대기 목록을 읽지 못했어요. 원본 사진은 앱에 남아 있어요." }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor [weak self] in
                if connected { await self?.uploadPending() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "yangpaca.photo-qr.network"))
        self.monitor = monitor
    }

    @discardableResult
    func connect(_ input: String) async -> Bool {
        errorMessage = nil
        guard let code = PhotoQRUploadPolicy.operatorCode(from: input) else {
            status = "사진관 연결에 필요한 코드를 찾지 못했어요."
            errorMessage = input.contains(PhotoQRUploadPolicy.origin.host ?? "")
                ? "복사한 주소에 촬영자 코드가 없거나 올바르지 않아요. 사이트를 연 뒤 주소를 복사하면 코드가 빠질 수 있어요. 채팅의 촬영자용 링크를 길게 눌러 복사하거나 코드만 붙여 넣어 주세요."
                : "이 사진관의 촬영자용 링크 또는 촬영자 코드를 붙여 넣어 주세요."
            return false
        }
        guard PhotoQRUploadPolicy.acceptsUploads() else { stopForDeadline(); return false }
        status = "사진관 연결을 확인하고 있어요…"
        var request = URLRequest(url: PhotoQRUploadPolicy.origin.appendingPathComponent("api/auth"))
        request.httpMethod = "POST"
        request.setValue("Bearer " + code, forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else {
                throw UploadError.message("사진관의 응답을 확인하지 못했어요. 잠시 후 다시 연결해 주세요.")
            }
            guard response.statusCode == 200 else {
                if response.statusCode == 401 {
                    throw UploadError.message("촬영자 코드가 일치하지 않아요. 이 채팅에서 받은 링크나 코드를 다시 붙여 넣어 주세요.")
                }
                let message = (try? JSONDecoder().decode(ServerError.self, from: data).error)
                    ?? "사진관에 연결하지 못했어요. 잠시 후 다시 시도해 주세요. (응답 \(response.statusCode))"
                throw UploadError.message(message)
            }
            struct AuthResponse: Decodable { let ok: Bool }
            guard response.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("application/json") == true,
                  response.url?.host == PhotoQRUploadPolicy.origin.host,
                  (try? JSONDecoder().decode(AuthResponse.self, from: data).ok) == true else {
                throw UploadError.message("사진관 대신 다른 안내 페이지가 열렸어요. 인터넷 연결을 확인하고 다시 시도해 주세요.")
            }
            try PhotoQRKeychain.save(code)
            isConfigured = true
            setEnabled(true)
            status = "연결됐어요. 다음 촬영부터 기억 카드를 자동으로 올려요."
            // setEnabled schedules queued uploads; connection feedback must not wait for them.
            return true
        } catch {
            errorMessage = friendly(error)
            status = "사진관을 연결하지 못했어요."
            return false
        }
    }

    func setEnabled(_ value: Bool) {
        guard !value || isConfigured else { return }
        if value && !PhotoQRUploadPolicy.acceptsUploads() { stopForDeadline(); return }
        isEnabled = value
        defaults.set(value, forKey: "photoQR.autoUpload")
        if !value {
            generation += 1
            retryTask?.cancel()
            status = "자동 전송이 꺼져 있어요. 이미 전송 중인 카드는 완료될 수 있어요."
        } else { Task { await uploadPending() } }
    }

    /// Called once from the successful capture callback, after the original is saved locally.
    func enqueueCapturedPhoto(_ data: Data, captureID: UUID) {
        guard isEnabled, isConfigured else { return }
        guard PhotoQRUploadPolicy.acceptsUploads() else { stopForDeadline(); return }
        let id = captureID.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        guard !preparing.contains(id), !state.pending.contains(where: { $0.id == id }),
              !state.receipts.contains(where: { $0.id == id }) else { return }
        guard state.pending.count + preparing.count < PhotoQRUploadPolicy.maximumPending else {
            errorMessage = "전송 대기 카드가 20장이에요. 먼저 대기 카드를 전송해 주세요. 원본 사진은 앱에 저장됐어요."
            return
        }
        preparing.insert(id)
        let ticket = generation
        Task { @MainActor in
            defer { preparing.remove(id) }
            status = "양파카 기억 카드를 만들고 있어요…"
            do {
                guard let photo = UIImage(data: data) else { throw UploadError.message("촬영한 사진을 열지 못했어요.") }
                let cardURL = try await MemoryShareCardExporter.export(photo: photo)
                defer { try? FileManager.default.removeItem(at: cardURL.deletingLastPathComponent()) }
                let png = try Data(contentsOf: cardURL)
                let jpeg = try await Task.detached(priority: .utility) { try PhotoQRCardEncoder.jpeg(from: png) }.value
                guard isEnabled, generation == ticket else { return }
                try prepareDirectory()
                let file = directory.appendingPathComponent(id + ".jpg")
                try jpeg.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                state.pending.append(Pending(id: id, created: Date()))
                do { try persist() } catch {
                    state.pending.removeAll { $0.id == id }
                    try? FileManager.default.removeItem(at: file)
                    throw error
                }
                refreshPublishedState()
                status = "기억 카드를 전송 대기 목록에 보관했어요."
                await uploadPending()
            } catch { errorMessage = friendly(error) }
        }
    }

    func resume() async { await uploadPending() }

    /// App reset clears this device's credentials/outbox without deleting anyone's server photo.
    func resetLocalConnection() {
        setEnabled(false)
        connectionGeneration += 1
        session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        isConfigured = false
        state = State()
        refreshPublishedState()
        do {
            try PhotoQRKeychain.remove()
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
            status = "사진관 연결을 해제했어요."
            errorMessage = nil
        } catch { errorMessage = "사진관 연결 정보를 지우지 못했어요. 다시 시도해 주세요." }
    }

    private func uploadPending() async {
        guard isEnabled, isConfigured, !isUploading else { return }
        guard PhotoQRUploadPolicy.acceptsUploads() else { stopForDeadline(); return }
        guard let code = try? PhotoQRKeychain.read() else {
            isConfigured = false
            setEnabled(false)
            errorMessage = "촬영자용 링크로 사진관을 다시 연결해 주세요."
            return
        }
        let connectionTicket = connectionGeneration
        isUploading = true
        errorMessage = nil
        defer { isUploading = false; refreshPublishedState() }
        while isEnabled, let next = state.pending.first {
            guard PhotoQRUploadPolicy.acceptsUploads() else { stopForDeadline(); return }
            // Old offline captures are not silently published days later.
            guard Date().timeIntervalSince(next.created) < 24 * 60 * 60 else {
                state.pending.removeFirst()
                try? persist()
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(next.id + ".jpg"))
                status = "24시간이 지난 대기 카드는 전송하지 않았어요. 원본은 앱에 남아 있어요."
                continue
            }
            var request = URLRequest(url: PhotoQRUploadPolicy.origin.appendingPathComponent("api/photos"))
            request.httpMethod = "POST"
            request.setValue("Bearer " + code, forHTTPHeaderField: "Authorization")
            request.setValue(PhotoQRUploadPolicy.origin.absoluteString, forHTTPHeaderField: "Origin")
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            request.setValue(next.id, forHTTPHeaderField: "X-Upload-ID")
            status = "기억 카드를 사진관으로 보내고 있어요…"
            do {
                let file = directory.appendingPathComponent(next.id + ".jpg")
                let (data, response) = try await session.upload(for: request, fromFile: file)
                guard connectionGeneration == connectionTicket else { return }
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard statusCode == 201 || statusCode == 200 else {
                    let message = (try? JSONDecoder().decode(ServerError.self, from: data).error) ?? "사진관이 전송을 받지 못했어요."
                    if statusCode == 401 || statusCode == 429 || statusCode == 503 {
                        setEnabled(false)
                    }
                    throw UploadError.message(message)
                }
                let result = try JSONDecoder().decode(UploadResponse.self, from: data)
                guard result.id == next.id, PhotoQRUploadPolicy.validatesPhotoURL(result.url, id: result.id),
                      result.expires.isFinite else { throw UploadError.message("사진관 응답을 확인하지 못했어요.") }
                state.receipts.insert(Receipt(id: result.id, url: result.url,
                    expires: Date(timeIntervalSince1970: result.expires / 1000), created: next.created), at: 0)
                state.receipts = Array(state.receipts.prefix(10))
                state.pending.removeAll { $0.id == next.id }
                try persist()
                try? FileManager.default.removeItem(at: file)
                status = "전송 완료! QR로 기억 카드를 건넬 수 있어요."
            } catch {
                errorMessage = friendly(error)
                if isEnabled { scheduleRetry() }
                return
            }
        }
    }

    private func scheduleRetry() {
        retryTask?.cancel()
        retryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(30)); try Task.checkCancellation() }
            catch { return }
            await self?.uploadPending()
        }
    }
    private func stopForDeadline() {
        isEnabled = false
        defaults.set(false, forKey: "photoQR.autoUpload")
        retryTask?.cancel()
        errorMessage = "무료 운영 기간이 끝나 자동 업로드를 중지했어요."
    }
    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
    private func persist() throws {
        try prepareDirectory()
        try JSONEncoder().encode(state).write(to: directory.appendingPathComponent("state.json"),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func refreshPublishedState() {
        pendingCount = state.pending.count
        receipts = state.receipts.filter { $0.expires > Date() }
    }
    private func friendly(_ error: Error) -> String {
        if let error = error as? UploadError { return error.localizedDescription }
        if error is URLError { return "인터넷 연결을 확인해 주세요. 카드는 대기 목록에 남아 있고, 앱이 열려 있을 때 자동으로 다시 시도해요." }
        return "기억 카드를 전송하지 못했어요. 원본은 앱에 남아 있어요."
    }
    enum UploadError: LocalizedError {
        case message(String)
        var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
    }
}

nonisolated enum PhotoQRCardEncoder {
    static func jpeg(from data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2400
              ] as CFDictionary) else { throw PhotoQRUploadService.UploadError.message("기억 카드를 변환하지 못했어요.") }
        for quality in [0.9, 0.8, 0.7, 0.6, 0.45, 0.3] {
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(destination), output.length <= PhotoQRUploadPolicy.maximumBytes { return output as Data }
        }
        throw PhotoQRUploadService.UploadError.message("카드가 1MB를 넘어서 전송하지 못했어요.")
    }
}

@MainActor
private enum PhotoQRKeychain {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Yangpaca") + ".PhotoQR",
         kSecAttrAccount as String: "operator"]
    }
    static func read() throws -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw PhotoQRUploadService.UploadError.message("촬영자 코드를 읽지 못했어요.") }
        return String(data: data, encoding: .utf8)
    }
    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw PhotoQRUploadService.UploadError.message("촬영자 코드를 삭제하지 못했어요.")
        }
    }
    static func save(_ code: String) throws {
        let attributes: [String: Any] = [kSecValueData as String: Data(code.utf8)]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item.merge(attributes) { _, value in value }
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw PhotoQRUploadService.UploadError.message("촬영자 코드를 안전하게 저장하지 못했어요.") }
        } else if status != errSecSuccess { throw PhotoQRUploadService.UploadError.message("촬영자 코드를 저장하지 못했어요.") }
    }
}
#endif
