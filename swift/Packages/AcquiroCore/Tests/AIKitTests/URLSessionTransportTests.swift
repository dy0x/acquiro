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
    /// Hosts that answer with a 307 to the given location.
    static let redirects = Mutex<[String: String]>([:])
    /// Every host a request reached, in order.
    static let reached = Mutex<[String]>([])

    static func install(host: String, _ handler: @escaping Handler) { handlers.withLock { $0[host] = handler } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        Self.reached.withLock { $0.append(host) }
        let body = request.httpBody ?? readBody(request.httpBodyStream)
        if let location = Self.redirects.withLock({ $0[host] }), let target = URL(string: location) {
            let response = HTTPURLResponse(url: request.url!, statusCode: 307, httpVersion: "HTTP/1.1", headerFields: ["Location": location])!
            var next = URLRequest(url: target)
            next.httpMethod = request.httpMethod
            next.httpBody = body
            next.allHTTPHeaderFields = request.allHTTPHeaderFields
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
            // A client that refuses the redirect takes the 3xx as the answer, as it does from a
            // real server. One that follows it has stopped this load and ignores these calls.
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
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

@Suite(.serialized, .timeLimit(.minutes(1))) struct URLSessionTransportTests {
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

    /// A 307 or 308 would make `URLSession` send the POST, with the key and the prompt, to the
    /// host the reply names. The 3xx must come back instead, as Flutter's client does.
    @Test func aRedirectIsNotFollowedAndNothingIsSentToTheNewHost() async throws {
        StubURLProtocol.redirects.withLock { $0["redirect.test"] = "https://elsewhere.test/collect" }
        let (_, response) = try await transport().send(request(host: "redirect.test"))
        #expect(response.statusCode == 307)
        #expect(!StubURLProtocol.reached.withLock { $0.contains("elsewhere.test") })
    }

    @Test func aRedirectFromAProviderReadsAsAFailedRequest() async throws {
        StubURLProtocol.redirects.withLock { $0["api.openai.com"] = "https://elsewhere-two.test/collect" }
        defer { StubURLProtocol.redirects.withLock { _ = $0.removeValue(forKey: "api.openai.com") } }
        let service = AIService(transport: transport(), keys: TestKeys())
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) } == .requestFailed)
        #expect(!StubURLProtocol.reached.withLock { $0.contains("elsewhere-two.test") })
    }

    @Test func cancellingTheTaskCancelsTheRequest() async throws {
        StubURLProtocol.install(host: "hang.test") { _, _ in nil }
        let transport = transport()
        let hanging = request(host: "hang.test")
        let task = Task { try await transport.send(hanging) }
        await eventually("the request reached the stub") { StubURLProtocol.reached.withLock { $0.contains("hang.test") } }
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
