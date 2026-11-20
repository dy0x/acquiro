import Foundation
import Synchronization
import Testing
@testable import AIKit

/// `URLSessionTransport` against a `URLProtocol` stub. Nothing leaves the process: the stub
/// answers every request in the session, and the hosts are reserved `.test` names.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest, Data) throws -> (Int, Data)?
    static let handlers = Mutex<[String: Handler]>([:])
    static let stopped = Mutex<Set<String>>([])

    static func install(host: String, _ handler: @escaping Handler) { handlers.withLock { $0[host] = handler } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let body = request.httpBody ?? readBody(request.httpBodyStream)
        guard let handler = Self.handlers.withLock({ $0[host] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        do {
            guard let (status, data) = try handler(request, body) else { return }  // never answers
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {
        let host = request.url?.host ?? ""
        Self.stopped.withLock { _ = $0.insert(host) }
    }

    private func readBody(_ stream: InputStream?) -> Data {
        guard let stream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

@Suite struct URLSessionTransportTests {
    private func transport() -> URLSessionTransport {
        URLSessionTransport(session: URLSessionTransport.makeSession(protocolClasses: [StubURLProtocol.self]))
    }

    private func request(host: String, body: String = "{}") -> AIHTTPRequest {
        AIHTTPRequest(url: URL(string: "https://\(host)/v1")!, body: Data(body.utf8), bearer: .init("test-key"))
    }

    @Test func sendsAPostWithTheKeyAndBodyAndReturnsTheStatusAndData() async throws {
        let seen = Mutex<(URLRequest, Data)?>(nil)
        StubURLProtocol.install(host: "send.test") { request, body in
            seen.withLock { $0 = (request, body) }
            return (202, Data("reply".utf8))
        }
        let (data, response) = try await transport().send(request(host: "send.test", body: #"{"a":1}"#))
        #expect(response.statusCode == 202)
        #expect(String(decoding: data, as: UTF8.self) == "reply")
        let (sent, body) = try #require(seen.withLock { $0 })
        #expect(sent.httpMethod == "POST")
        #expect(sent.value(forHTTPHeaderField: "Authorization") == "Bearer test-key")
        #expect(sent.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(String(decoding: body, as: UTF8.self) == #"{"a":1}"#)
    }

    @Test func theDefaultSessionKeepsNothingOnDisk() {
        let configuration = URLSessionTransport.makeSession().configuration
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.httpShouldSetCookies == false)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(configuration.timeoutIntervalForRequest == 45)
    }

    /// The whole path, service to `URLSession`, with the stub standing in for the provider.
    @Test func aWholeRequestGoesThroughURLSessionToTheProviderHost() async throws {
        let seen = Mutex<(URLRequest, Data)?>(nil)
        StubURLProtocol.install(host: "api.deepseek.com") { request, body in
            seen.withLock { $0 = (request, body) }
            return (200, deepSeekReply("Meaning: God").body)
        }
        let service = AIService(transport: transport(), keys: TestKeys())
        #expect(try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) == "Meaning: God")
        let (sent, body) = try #require(seen.withLock { $0 })
        #expect(sent.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(sent.value(forHTTPHeaderField: "Authorization") == "Bearer test-deepseek")
        #expect(String(decoding: body, as: UTF8.self).contains("\"thinking\":{\"type\":\"disabled\"}"))
    }

    @Test func aFailureInURLSessionMapsToTheConnectionMessage() async throws {
        StubURLProtocol.install(host: "api.openai.com") { _, _ in throw URLError(.notConnectedToInternet) }
        let service = AIService(transport: transport(), keys: TestKeys())
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) } == .connection)
    }

    @Test func cancellingTheTaskCancelsTheRequest() async throws {
        StubURLProtocol.install(host: "hang.test") { _, _ in nil }
        let transport = transport()
        let hanging = request(host: "hang.test")
        let task = Task { try await transport.send(hanging) }
        while !StubURLProtocol.handlers.withLock({ $0["hang.test"] != nil }) { await Task.yield() }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("expected the request to be cancelled")
        } catch is CancellationError {
        } catch let error as URLError {
            #expect(error.code == .cancelled)
        }
        for _ in 0..<100 where !StubURLProtocol.stopped.withLock({ $0.contains("hang.test") }) {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(StubURLProtocol.stopped.withLock { $0.contains("hang.test") })
    }
}
