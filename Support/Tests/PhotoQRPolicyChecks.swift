import Foundation

@main
struct PhotoQRPolicyChecks {
    static func main() {
        let key = "test-key-abcdefghijklmnop"
        precondition(PhotoQRUploadPolicy.operatorCode(from: key) == key)
        precondition(PhotoQRUploadPolicy.operatorCode(from: PhotoQRUploadPolicy.origin.absoluteString + "/#admin=" + key) == key)
        let link = PhotoQRUploadPolicy.origin.absoluteString + "/#admin=" + key
        precondition(PhotoQRUploadPolicy.operatorCode(from: "[촬영자용 링크](" + link + ")") == key)
        precondition(PhotoQRUploadPolicy.operatorCode(from: "<" + link + ">") == key)
        precondition(PhotoQRUploadPolicy.operatorCode(from: "  " + link + "\n") == key)
        precondition(PhotoQRUploadPolicy.operatorCode(from: PhotoQRUploadPolicy.origin.absoluteString + "/") == nil)
        precondition(PhotoQRUploadPolicy.operatorCode(from: "https://other.example/#admin=" + key) == nil)
        precondition(PhotoQRUploadPolicy.operatorCode(from: "http://one-photo-qr-nov17.hhwbgh47kj.chatgpt.site/#admin=" + key) == nil)
        precondition(PhotoQRUploadPolicy.operatorCode(from: "https://one-photo-qr-nov17.hhwbgh47kj.chatgpt.site@other.example/#admin=" + key) == nil)
        precondition(PhotoQRUploadPolicy.operatorCode(from: "short") == nil)
        precondition(PhotoQRUploadPolicy.operatorCode(from: key + "\r\nInjected: true") == nil)
        let id = String(repeating: "a", count: 32)
        precondition(PhotoQRUploadPolicy.validatesPhotoURL(PhotoQRUploadPolicy.origin.appendingPathComponent("p/" + id), id: id))
        precondition(!PhotoQRUploadPolicy.validatesPhotoURL(URL(string: "https://other.example/p/" + id)!, id: id))
        precondition(!PhotoQRUploadPolicy.validatesPhotoURL(URL(string: PhotoQRUploadPolicy.origin.absoluteString + "/p/" + id + "?admin=secret")!, id: id))
        let formatter = ISO8601DateFormatter()
        precondition(formatter.string(from: PhotoQRUploadPolicy.uploadEnds) == "2026-12-29T00:00:00Z")
        precondition(PhotoQRUploadPolicy.acceptsUploads(at: PhotoQRUploadPolicy.uploadEnds.addingTimeInterval(-1)))
        precondition(!PhotoQRUploadPolicy.acceptsUploads(at: PhotoQRUploadPolicy.uploadEnds))
        print("PASS: operator link validation, recipient URL validation, free-operation cutoff")
    }
}
