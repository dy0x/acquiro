import Foundation

/// The one place `AIService` touches the network. Tests give it a fake; the app gives it
/// `URLSessionTransport`. Implementations must honour task cancellation, because that is how
/// the service stops a request nobody is waiting for any more, and how a timeout takes effect.
public protocol AITransport: Sendable {
    func send(_ request: AIHTTPRequest) async throws -> (Data, HTTPURLResponse)
}

/// `AITransport` over `URLSession`. The default session is ephemeral and keeps nothing: no
/// cache, no cookies, no credential storage, so a prompt or a key is not written to disk by
/// the system. It never follows a redirect: `URLSession` would resend the POST, with its
/// `Authorization` header and the prompt, to whatever host the reply names. The 3xx comes back
/// as an ordinary status and reads as a failed request, as it does in Flutter.
public struct URLSessionTransport: AITransport {
    private let session: URLSession

    public init(session: URLSession = URLSessionTransport.makeSession()) {
        self.session = session
    }

    public static func makeSession(protocolClasses: [AnyClass]? = nil) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = AIService.defaultTimeout.timeInterval
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        return URLSession(configuration: configuration, delegate: RefuseRedirects(), delegateQueue: nil)
    }

    public func send(_ request: AIHTTPRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request.urlRequest)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// Answers every redirect with "do not follow", so the redirect response is the result.
private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
