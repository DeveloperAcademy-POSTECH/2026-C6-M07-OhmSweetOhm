import Foundation

private final class GeminiStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Int, Data))?
    nonisolated(unsafe) static var calls = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.calls += 1
        do {
            let (code, data) = try Self.handler!(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

@main
struct GeminiEmotionChecks {
    @MainActor static func main() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GeminiStub.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let credentials = OSOGeminiEmotionReasoner.Configuration(apiKey: "test-key")
        let reasoner = OSOGeminiEmotionReasoner(configuration: credentials, session: session, minimumInterval: 0)
        for (name, expected) in [
            ("idle", OSOEmotion.idle), ("greeting", .greeting), ("happy", .happy),
            ("surprised", .surprised), ("questioned", .questioned),
            ("disappointed", .disappointed), ("angry", .angry)
        ] {
            GeminiStub.handler = { request in
                assert(request.url?.host == "generativelanguage.googleapis.com")
                assert(request.url?.path == "/v1beta/models/gemini-3.5-flash-lite:generateContent")
                assert(request.url?.query == nil)
                assert(request.value(forHTTPHeaderField: "x-goog-api-key") == "test-key")
                assert(request.httpMethod == "POST")
                let body: Data
                if let data = request.httpBody { body = data }
                else {
                    let stream = request.httpBodyStream!
                    stream.open()
                    defer { stream.close() }
                    var data = Data()
                    var bytes = [UInt8](repeating: 0, count: 1024)
                    while stream.hasBytesAvailable {
                        let count = stream.read(&bytes, maxLength: bytes.count)
                        if count <= 0 { break }
                        data.append(contentsOf: bytes.prefix(count))
                    }
                    body = data
                }
                let json = try JSONSerialization.jsonObject(with: body) as! [String: Any]
                let generation = json["generationConfig"] as! [String: Any]
                assert(generation["responseMimeType"] as? String == "application/json")
                let contents = json["contents"] as! [[String: Any]]
                let parts = contents[0]["parts"] as! [[String: String]]
                assert(parts[0]["text"] == "{\"utterance\":\"안녕\"}")
                return (200, try response(emotion: name))
            }
            let result = try await reasoner.infer("{\"utterance\":\"안녕\"}")
            assert(result == expected)
        }

        // Reject malformed, blocked, incomplete and out-of-schema answers.
        for data in [
            Data("not JSON".utf8), Data("{}".utf8),
            try response(emotion: "unknown"),
            try response(emotion: "happy", finish: "MAX_TOKENS"),
            try response(emotion: "angry", finish: "SAFETY")
        ] {
            GeminiStub.handler = { _ in (200, data) }
            do { _ = try await reasoner.infer("test"); fatalError("Invalid response accepted") }
            catch OSOGeminiEmotionReasoner.Failure.invalidResponse {}
        }

        for (code, expected) in [(400, "요청"), (401, "키"), (403, "권한"), (404, "모델"), (500, "서버")] {
            GeminiStub.handler = { _ in (code, Data()) }
            do { _ = try await reasoner.infer("test"); fatalError("HTTP failure accepted") }
            catch let error as OSOGeminiEmotionReasoner.Failure { assert(error.status.contains(expected)) }
        }
        GeminiStub.handler = { _ in throw URLError(.notConnectedToInternet) }
        do { _ = try await reasoner.infer("test"); fatalError("Network failure accepted") }
        catch let error as URLError { assert(error.code == .notConnectedToInternet) }

        GeminiStub.handler = { _ in (429, Data()) }
        do { _ = try await reasoner.infer("test"); fatalError("Quota failure accepted") }
        catch OSOGeminiEmotionReasoner.Failure.quota {}
        let before = GeminiStub.calls
        do { _ = try await reasoner.infer("test"); fatalError("Cooldown ignored") }
        catch OSOGeminiEmotionReasoner.Failure.quota {}
        assert(GeminiStub.calls == before)
        let missing = OSOGeminiEmotionReasoner(configuration: .init(apiKey: "  "), session: session)
        do { _ = try await missing.infer("test"); fatalError("Missing key accepted") }
        catch OSOGeminiEmotionReasoner.Failure.missingKey {}
        assert(GeminiStub.calls == before)
        print("PASS: all seven emotions, REST input/authentication, invalid/blocked/truncated responses, HTTP/network failures, quota cooldown, and missing-key fallback (no live API calls)")
    }

    private static func response(emotion: String, finish: String = "STOP") throws -> Data {
        try JSONSerialization.data(withJSONObject: ["candidates": [[
            "finishReason": finish,
            "content": ["parts": [
                ["text": "internal thought ignored", "thought": true],
                ["text": "{\"emotion\":\"\(emotion)\"}"]
            ]]
        ]]])
    }
}
