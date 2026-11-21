import Foundation

/// The one place picture search touches the network. Tests give it a fake; the app gives it
/// `URLSessionImageTransport`. It must honour task cancellation and must not follow redirects:
/// a 3xx comes back as an ordinary status, so a Bing consent or challenge redirect is a
/// failed Bing search, as in Flutter.
public protocol ImageSearchTransport: Sendable {
    func get(_ url: URL) async throws -> (Data, HTTPURLResponse)
}

/// A search that found nothing usable because the sources could not be reached. Bing's
/// trouble alone is never one: Wikipedia and Commons are tried next, and this is thrown only
/// when both of them fail too.
public enum ImageSearchError: Error, Sendable, Equatable {
    /// No connection.
    case offline
    /// No answer within 10 seconds.
    case timedOut
    /// A source answered with an error or something unreadable.
    case unavailable

    public init(_ error: any Error) {
        if let error = error as? ImageSearchError { self = error; return }
        if let error = error as? URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
                 .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                self = .offline
            case .timedOut:
                self = .timedOut
            default:
                self = .unavailable
            }
            return
        }
        self = .unavailable
    }

    public var message: String {
        switch self {
        case .offline: "Images need an internet connection. Check your connection and try again."
        case .timedOut: "The image search took too long to answer. Try again."
        case .unavailable: "Bing, Wikipedia and Wikimedia Commons could not be searched right now. Try again later."
        }
    }
}

/// Finds up to eight pictures for a query. Port of Flutter's `WikimediaImageSearchService.search`:
/// Bing first; if Bing fails, refuses, or finds nothing, the Wikipedia article's lead picture
/// and then matching Wikimedia Commons files. Results are kept in memory by query and kind,
/// so a planned query never reuses a dictionary query's stricter results. Failures are not kept.
///
/// Throws `ImageSearchError` when neither Wikipedia nor Commons could be searched, or
/// `CancellationError` when the calling task is cancelled.
public actor ImageSearchService {
    /// Flutter waits 10 seconds for each source.
    public static let timeout: Duration = .seconds(10)
    static let cacheLimit = 128

    private let transport: any ImageSearchTransport
    private var cache: [String: [ImageResult]] = [:]
    private var cacheOrder: [String] = []

    public init(transport: any ImageSearchTransport = URLSessionImageTransport()) {
        self.transport = transport
    }

    public func search(_ query: ImageSearchQuery) async throws -> [ImageResult] {
        guard !query.text.isEmpty else { return [] }
        let key = "chineseCUV|\(query.kind == .planned)|\(query.text)".lowercased()
        if let cached = cache[key] { return cached }

        if let bing = try await searchBing(query.text), !bing.isEmpty {
            store(bing, for: key)
            return bing
        }

        var results: [ImageResult] = []
        var seen: Set<URL> = []
        var lastError: ImageSearchError?
        var succeeded = false
        for source in [Source.wikipedia, .commons] {
            do {
                for result in try await search(source, query) where seen.insert(result.imageURL).inserted {
                    results.append(result)
                }
                succeeded = true
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if Task.isCancelled { throw CancellationError() }
                lastError = ImageSearchError(error)
            }
        }
        if !succeeded, let lastError { throw lastError }
        let limited = Array(results.prefix(ImageProviders.limit))
        store(limited, for: key)
        return limited
    }

    private enum Source { case wikipedia, commons }

    /// Nil when Bing could not be used: an error, a redirect, a challenge page or a timeout.
    private func searchBing(_ query: String) async throws -> [ImageResult]? {
        do {
            let (data, response) = try await send(ImageProviders.bingURL(query))
            return ImageProviders.bingResults(status: response.statusCode, data: data)
        } catch {
            if Task.isCancelled { throw CancellationError() }
            return nil
        }
    }

    private func search(_ source: Source, _ query: ImageSearchQuery) async throws -> [ImageResult] {
        switch source {
        case .wikipedia:
            return ImageProviders.wikipediaResults(try await json(ImageProviders.wikipediaURL(query.text)))
        case .commons:
            guard let url = ImageProviders.commonsURL(query) else { return [] }
            return ImageProviders.commonsResults(try await json(url), query: query)
        }
    }

    private func json(_ url: URL) async throws -> [String: Any] {
        let (data, response) = try await send(url)
        guard response.statusCode == 200,
              let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              body["error"] == nil else { throw ImageSearchError.unavailable }
        return body
    }

    /// Flutter's `.timeout(10s)` around each request.
    private func send(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        let transport = transport
        return try await withThrowingTaskGroup(of: (Data, HTTPURLResponse)?.self) { group in
            group.addTask { try await transport.get(url) }
            group.addTask {
                try await Task.sleep(for: Self.timeout)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next(), let value = first else { throw ImageSearchError.timedOut }
            return value
        }
    }

    private func store(_ results: [ImageResult], for key: String) {
        if cache.updateValue(results, forKey: key) == nil { cacheOrder.append(key) }
        if cacheOrder.count > Self.cacheLimit {
            cache.removeValue(forKey: cacheOrder.removeFirst())
        }
    }
}

/// `ImageSearchTransport` over an ephemeral `URLSession`: no cache, no cookies, no stored
/// credentials, and redirects are never followed. Requests name the app in `User-Agent`, as
/// Wikimedia asks of API clients and as Flutter does.
public struct URLSessionImageTransport: ImageSearchTransport {
    public static let userAgent = "Acquiro/1.0 (https://github.com/dy0x/Acquiro)"
    private let session: URLSession

    public init(session: URLSession = URLSessionImageTransport.makeSession()) {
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
        configuration.timeoutIntervalForRequest = 10
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        return URLSession(configuration: configuration, delegate: RefuseRedirects(), delegateQueue: nil)
    }

    public func get(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
