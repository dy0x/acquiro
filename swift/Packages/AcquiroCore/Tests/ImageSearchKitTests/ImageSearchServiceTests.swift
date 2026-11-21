import Foundation
import Synchronization
import Testing
@testable import ImageSearchKit

// Ports of Flutter's `test/image_search_service_test.dart`. Nothing here touches the network:
// the transport is a fake that answers by host.

/// Answers each request with the handler's response and records the URLs asked for.
final class FakeTransport: ImageSearchTransport {
    typealias Handler = @Sendable (URL) throws -> (Int, String)
    private let handler: Handler
    private let log = Mutex<[URL]>([])

    init(_ handler: @escaping Handler) { self.handler = handler }

    var requests: [URL] { log.withLock { $0 } }
    var hosts: [String] { requests.map { $0.host() ?? "" } }

    func get(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        log.withLock { $0.append(url) }
        let (status, body) = try handler(url)
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

extension URL {
    var queryValues: [String: String] {
        let items = URLComponents(url: self, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
    }
}

private func json(_ value: Any) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self)
}

private func commonsPage(_ title: String, description: String = "", index: Int = 1) -> [String: Any] {
    [
        "index": index,
        "title": "File:\(title)",
        "imageinfo": [[
            "thumburl": "https://example.org/\(index)-thumb.jpg",
            "url": "https://example.org/\(index).jpg",
            "descriptionurl": "https://example.org/\(index)",
            "extmetadata": ["ImageDescription": ["value": description]],
        ]],
    ]
}

/// An `iusc` anchor whose `m` attribute is the metadata's JSON, attribute-escaped as Dart's
/// `HtmlEscape(HtmlEscapeMode.attribute)` does.
private func bingAnchor(_ metadata: [String: Any]) -> String {
    let escaped = json(metadata)
        .replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "\"", with: "&quot;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
    return "<a class=\"extra iusc\" m=\"\(escaped)\"></a>"
}

private func bingMetadata(image: String = "https://images.test/a.jpg") -> [String: Any] {
    ["murl": image, "turl": "https://images.test/thumb.jpg", "purl": "https://publisher.test/page?x=1&y=2", "t": "A \"garden\" & trees"]
}

private let emptyWikipedia = #"{"query":{"pages":[]}}"#
private let emptyCommons = #"{"query":{"pages":{}}}"#

@Test func bingIsFirstWithStrictSafeSearchAndKeepsSourceAddresses() async throws {
    let transport = FakeTransport { _ in (200, bingAnchor(bingMetadata())) }
    let service = ImageSearchService(transport: transport)
    let results = try await service.search(ImageSearchQuery("garden & trees", kind: .dictionary))
    #expect(transport.hosts == ["www.bing.com"])
    let request = try #require(transport.requests.first)
    #expect(request.path() == "/images/async")
    #expect(request.queryValues == ["q": "garden & trees", "adlt": "strict", "mmasync": "1", "count": "35", "first": "1"])
    // The ampersand is encoded, so it cannot start another parameter.
    #expect(request.absoluteString.contains("q=garden%20%26%20trees"))
    let result = try #require(results.first)
    #expect(results.count == 1)
    #expect(result.imageURL.absoluteString == "https://images.test/a.jpg")
    #expect(result.thumbnailURL.absoluteString == "https://images.test/thumb.jpg")
    #expect(result.sourceURL.absoluteString == "https://publisher.test/page?x=1&y=2")
    #expect(result.title == "A \"garden\" & trees")
    #expect(result.provider == .bing)
    #expect(result.sourceHost == "publisher.test")
    // Kept: the same search does not ask again.
    _ = try await service.search(ImageSearchQuery("garden & trees", kind: .dictionary))
    #expect(transport.requests.count == 1)
}

@Test func malformedAndUnsafeBingRecordsAreSkippedDeduplicatedAndLimited() async throws {
    var parts = [
        #"<a class="iusc" m="not json"></a>"#,
        #"<a class="iusc" m="[]"></a>"#,
        bingAnchor(["murl": 12]),
    ]
    for url in ["javascript:alert(1)", "//images.test/a", "file:///tmp/a", "https://user:password@images.test/a", "https://images.test/white space"] {
        parts.append(bingAnchor(bingMetadata(image: url)))
    }
    parts.append(bingAnchor(bingMetadata().merging(["turl": "data:image/png;base64,abc"]) { $1 }))
    parts.append(bingAnchor(bingMetadata().merging(["purl": "javascript:alert(1)"]) { $1 }))
    parts.append(bingAnchor(bingMetadata()))
    parts.append(bingAnchor(bingMetadata()))
    for index in 0..<12 {
        parts.append(bingAnchor(bingMetadata(image: "http://images.test/\(index).jpg").merging(["t": NSNull(), "desc": "Description \(index)"]) { $1 }))
    }
    let html = parts.joined()
    let transport = FakeTransport { url in
        #expect(url.host() == "www.bing.com")
        return (200, html)
    }
    let results = try await ImageSearchService(transport: transport).search(ImageSearchQuery("garden", kind: .dictionary))
    #expect(results.count == 8)
    #expect(Set(results.map(\.imageURL)).count == 8)
    #expect(results[1].title == "Description 0")
}

/// Every Bing failure goes to Wikipedia, then Commons, once each, with no retry of Bing.
@Test(arguments: ["status", "redirect", "challenge", "empty", "malformed", "network", "oversized"])
func bingTroubleFallsBackToWikimediaWithoutRetrying(mode: String) async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com":
            if mode == "network" { throw URLError(.notConnectedToInternet) }
            let body = switch mode {
            case "challenge": #"<form id="captcha"></form>"# + bingAnchor(bingMetadata())
            case "malformed": #"<a class="iusc" m="{broken}"></a>"#
            case "oversized": bingAnchor(bingMetadata()) + String(repeating: " ", count: 2 * 1024 * 1024)
            default: ""
            }
            return (mode == "status" ? 429 : mode == "redirect" ? 302 : 200, body)
        case "en.wikipedia.org":
            return (200, emptyWikipedia)
        default:
            return (200, json(["query": ["pages": ["1": commonsPage("Garden.jpg")]]]))
        }
    }
    let results = try await ImageSearchService(transport: transport).search(ImageSearchQuery("garden", kind: .dictionary))
    #expect(results.map(\.title) == ["Garden.jpg"])
    #expect(results.first?.provider == .commons)
    #expect(transport.hosts == ["www.bing.com", "en.wikipedia.org", "commons.wikimedia.org"])
}

@Test func plannedQueriesUseKeywordsAndRelevantFileDescriptions() async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com": return (200, "")
        case "en.wikipedia.org": return (200, emptyWikipedia)
        default:
            return (200, json(["query": ["pages": [
                "1": commonsPage("Sunlit garden sculpture.jpg", index: 1),
                "2": commonsPage("Forest path.jpg", index: 2),
                "3": commonsPage("DSC123.jpg", description: "<p>A path through the garden.</p>", index: 3),
                "4": commonsPage("Sunlit garden path.jpg", index: 4),
                "5": commonsPage("Pathology.jpg", description: "Sunlit garden", index: 5),
            ]]]))
        }
    }
    let service = ImageSearchService(transport: transport)
    let planned = try await service.search(ImageSearchQuery("sunlit garden path", kind: .planned))
    let commons = { transport.requests.filter { $0.host() == "commons.wikimedia.org" }.map { $0.queryValues["gsrsearch"] ?? "" } }
    #expect(commons() == ["sunlit garden path filetype:bitmap"])
    #expect(planned.map(\.title) == ["Sunlit garden path.jpg", "DSC123.jpg"])
    // The same words as a dictionary query must not reuse the looser planned results.
    let strict = try await service.search(ImageSearchQuery("sunlit garden path", kind: .dictionary))
    #expect(commons().last == "\"sunlit garden path\" filetype:bitmap")
    #expect(strict.map(\.title) == ["Sunlit garden path.jpg"])
}

@Test(arguments: ["shepherd's well-lit garden", "shepherd’s well-lit garden"])
func strictMatchingNormalizesHyphensAndApostrophes(query: String) async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com": return (200, "")
        case "en.wikipedia.org": return (200, emptyWikipedia)
        default:
            #expect(url.queryValues["gsrsearch"] == "\"\(query)\" filetype:bitmap")
            return (200, json(["query": ["pages": [
                "1": commonsPage("Shepherd\u{2019}s well lit garden.jpg"),
                "2": commonsPage("Shepherds garden.jpg", index: 2),
            ]]]))
        }
    }
    let results = try await ImageSearchService(transport: transport).search(ImageSearchQuery(query, kind: .dictionary))
    #expect(results.map(\.title) == ["Shepherd’s well lit garden.jpg"])
}

@Test func theQueryGoesToEverySourceUnchanged() async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com": (200, "")
        case "en.wikipedia.org": (200, emptyWikipedia)
        default: (200, emptyCommons)
        }
    }
    _ = try await ImageSearchService(transport: transport).search(ImageSearchQuery("lamb", kind: .dictionary))
    let requests = transport.requests
    #expect(requests[0].queryValues["q"] == "lamb")
    #expect(requests[1].queryValues["titles"] == "lamb")
    #expect(requests[1].queryValues["pilicense"] == "free")
    #expect(requests[2].queryValues["gsrsearch"] == "\"lamb\" filetype:bitmap")
}

@Test func theArticlePictureComesFirstAndIncidentalCommonsFilesAreRejected() async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com": return (200, "")
        case "en.wikipedia.org":
            return (200, json(["query": ["pages": [[
                "title": "Sheep", "pageimage": "Sheep in field.jpg",
                "thumbnail": ["source": "https://example.org/sheep-thumb.jpg"],
                "original": ["source": "https://example.org/sheep.jpg"],
            ]]]]))
        default:
            #expect(url.queryValues["gsrsearch"] == "\"sheep\" filetype:bitmap")
            return (200, json(["query": ["pages": [
                "1": ["index": 1, "title": "File:Village festival.jpg", "imageinfo": [[
                    "thumburl": "https://example.org/festival-thumb.jpg", "url": "https://example.org/festival.jpg",
                    "descriptionurl": "https://example.org/festival"]]],
                "2": ["index": 2, "title": "File:Sheep grazing.jpg", "imageinfo": [[
                    "thumburl": "https://example.org/grazing-thumb.jpg", "url": "https://example.org/grazing.jpg",
                    "descriptionurl": "https://example.org/grazing"]]],
            ]]]))
        }
    }
    let results = try await ImageSearchService(transport: transport).search(ImageSearchQuery("sheep", kind: .dictionary))
    #expect(results.map(\.title) == ["Sheep", "Sheep grazing.jpg"])
    #expect(results.map(\.provider) == [.wikipedia, .commons])
    #expect(results[0].sourceURL.absoluteString == "https://en.wikipedia.org/wiki/File:Sheep_in_field.jpg")
}

@Test(arguments: [true, false])
func aFailedWikipediaFallsThroughAndDisambiguationPicturesAreSkipped(wikipediaFails: Bool) async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com": return (200, "")
        case "en.wikipedia.org":
            if wikipediaFails { return (503, "") }
            return (200, json(["query": ["pages": [[
                "title": "Sheep", "pageimage": "Wrong.jpg", "pageprops": ["disambiguation": ""],
                "thumbnail": ["source": "https://example.org/wrong.jpg"], "original": ["source": "https://example.org/wrong.jpg"],
            ]]]]))
        default: return (200, emptyCommons)
        }
    }
    let service = ImageSearchService(transport: transport)
    let query = ImageSearchQuery("sheep", kind: .dictionary)
    if wikipediaFails {
        await #expect(throws: ImageSearchError.unavailable) { try await service.search(query) }
    } else {
        #expect(try await service.search(query).isEmpty)
    }
}

// MARK: Failures the reader sees

@Test func whenEverySourceFailsTheErrorSaysWhy() async {
    let offline = FakeTransport { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: ImageSearchError.offline) {
        try await ImageSearchService(transport: offline).search(ImageSearchQuery("sheep", kind: .dictionary))
    }
    let refused = FakeTransport { url in url.host() == "www.bing.com" ? (200, "") : (500, "") }
    await #expect(throws: ImageSearchError.unavailable) {
        try await ImageSearchService(transport: refused).search(ImageSearchQuery("sheep", kind: .dictionary))
    }
    let apiError = FakeTransport { url in url.host() == "www.bing.com" ? (403, "") : (200, #"{"error":{"code":"x"}}"#) }
    await #expect(throws: ImageSearchError.unavailable) {
        try await ImageSearchService(transport: apiError).search(ImageSearchQuery("sheep", kind: .dictionary))
    }
    #expect(ImageSearchError(URLError(.timedOut)) == .timedOut)
    #expect(ImageSearchError.offline.message.contains("internet connection"))
}

/// One source failing still allows useful results from the other.
@Test func oneWikimediaSourceFailingStillShowsTheOther() async throws {
    let transport = FakeTransport { url in
        switch url.host() {
        case "www.bing.com": throw URLError(.timedOut)
        case "en.wikipedia.org": throw URLError(.networkConnectionLost)
        default: return (200, json(["query": ["pages": ["1": commonsPage("Sheep.jpg")]]]))
        }
    }
    let results = try await ImageSearchService(transport: transport).search(ImageSearchQuery("sheep", kind: .dictionary))
    #expect(results.map(\.title) == ["Sheep.jpg"])
}

/// A failure is not kept, so Retry asks the sources again.
@Test func failuresAreNotKept() async throws {
    let fail = Mutex(true)
    let transport = FakeTransport { url in
        if fail.withLock({ $0 }) { throw URLError(.notConnectedToInternet) }
        return url.host() == "www.bing.com" ? (200, bingAnchor(bingMetadata())) : (200, emptyCommons)
    }
    let service = ImageSearchService(transport: transport)
    await #expect(throws: ImageSearchError.offline) { try await service.search(ImageSearchQuery("garden", kind: .planned)) }
    fail.withLock { $0 = false }
    #expect(try await service.search(ImageSearchQuery("garden", kind: .planned)).count == 1)
}

@Test func entitiesInAttributesAreDecodedOnlyWhenValid() {
    #expect(HTMLAnchors.decodeEntities("&quot;a&quot; &amp; &#39;b&#x27; &lt;&gt;") == "\"a\" & 'b' <>")
    #expect(HTMLAnchors.decodeEntities("&#xD800; &#0; &nbsp;") == "&#xD800; &#0; &nbsp;")
    let anchors = HTMLAnchors.attributes(in: Array(#"<A HREF='x' Class="iusc" m="{}"><abbr title="no"><a>"#.utf8))
    #expect(anchors.count == 2)
    #expect(anchors[0]["class"] == "iusc")
    #expect(anchors[0]["href"] == "x")
}

/// An empty response cannot settle the search while another source is temporarily unavailable.
@Test(arguments: ["en.wikipedia.org", "commons.wikimedia.org"])
func aPartialEmptySearchCanBeRetried(failingHost: String) async throws {
    let failing = Mutex(true)
    let transport = FakeTransport { url in
        if url.host() == "www.bing.com" { return (200, "") }
        if failing.withLock({ $0 }), url.host() == failingHost { throw URLError(.timedOut) }
        if !failing.withLock({ $0 }), url.host() == "commons.wikimedia.org" {
            return (200, json(["query": ["pages": ["1": commonsPage("Sheep.jpg")]]]))
        }
        return (200, url.host() == "en.wikipedia.org" ? emptyWikipedia : emptyCommons)
    }
    let service = ImageSearchService(transport: transport)
    let query = ImageSearchQuery("sheep", kind: .dictionary)
    await #expect(throws: ImageSearchError.timedOut) { try await service.search(query) }
    failing.withLock { $0 = false }
    #expect(try await service.search(query).map(\.title) == ["Sheep.jpg"])
    #expect(transport.requests.count == 6)
}
