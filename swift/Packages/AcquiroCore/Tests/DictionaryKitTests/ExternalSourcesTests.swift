import Foundation
import Testing
@testable import DictionaryKit

private struct DartLink: Decodable {
    let label: String
    let uri: String
    let fallback: String?
    let subtitle: String?
    let host: String
}

private struct DartWord: Decodable {
    let word: String
    let links: [DartLink]
}

/// Ground truth captured by calling Flutter's `buildExternalDictionaryLinks` on each word in a
/// throwaway `flutter test` (see the fixture's neighbours for the same approach).
private func dartWords() throws -> [DartWord] {
    let url = try #require(Bundle.module.url(forResource: "dart-study-links", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode([DartWord].self, from: Data(contentsOf: url))
}

// Port of test/external_dictionary_links_test.dart. The Latin case waits for Latin links.
@Test func plecoLinkUsesAppDeepLinkWithEncodedQueryAndFallback() throws {
    let links = ExternalSourceLink.links(for: .chinese, query: "你好")
    let pleco = try #require(links.first)
    #expect(pleco.label == "Pleco")
    #expect(pleco.url.absoluteString == "plecoapi://x-callback-url/s?q=%E4%BD%A0%E5%A5%BD")
    #expect(pleco.fallbackURL != nil)
    #expect(pleco.subtitle == "Open in Pleco")
    #expect(pleco.url.scheme == ExternalSourceLink.plecoScheme)
}

@Test func chineseRowsAndOrder() {
    let links = ExternalSourceLink.links(for: .chinese, query: "神")
    #expect(links.map(\.label) == ["Pleco", "Wiktionary", "MDBG"])
    #expect(links.map(\.displaySubtitle) == ["Open in Pleco", "en.wiktionary.org", "mdbg.net"])
    #expect(links.dropFirst().allSatisfy { $0.fallbackURL == nil && $0.url.scheme == "https" })
    #expect(links[0].fallbackURL == links[2].url)
}

@Test func linksMatchDartForPunctuationAndRareCharacters() throws {
    let words = try dartWords()
    #expect(words.count > 30)
    for expected in words {
        let actual = ExternalSourceLink.links(for: .chinese, query: expected.word)
        #expect(actual.count == expected.links.count, "row count for \(expected.word.debugDescription)")
        for (swift, dart) in zip(actual, expected.links) {
            let name = "\(dart.label) for \(expected.word.debugDescription)"
            #expect(swift.label == dart.label, "\(name)")
            #expect(swift.url.absoluteString == dart.uri, "\(name)")
            #expect(swift.fallbackURL?.absoluteString == dart.fallback, "\(name) fallback")
            #expect(swift.subtitle == dart.subtitle, "\(name) subtitle")
            // Flutter's list shows `subtitle ?? uri.host without www.`.
            let host = dart.host.hasPrefix("www.") ? String(dart.host.dropFirst(4)) : dart.host
            #expect(swift.displaySubtitle == (dart.subtitle ?? host), "\(name) displayed line")
        }
    }
}

@Test func encodingKeepsOnlyDartsUnreservedSet() {
    // Kept as is, exactly Dart's set.
    #expect(percentEncodedComponent("AZaz09-_.!~*'()") == "AZaz09-_.!~*'()")
    // Everything else is encoded, including what Swift's urlQueryAllowed or urlPathAllowed keep.
    #expect(percentEncodedComponent(" /?&=:;,@+$#%[]\"<>\\^`{}|") == "%20%2F%3F%26%3D%3A%3B%2C%40%2B%24%23%25%5B%5D%22%3C%3E%5C%5E%60%7B%7D%7C")
    // UTF-8, capital hex, supplementary plane as one four-byte sequence.
    #expect(percentEncodedComponent("𠮷") == "%F0%A0%AE%B7")
    #expect(percentEncodedComponent("é") == "%C3%A9")
    // No Unicode normalization: a decomposed é stays two scalars.
    #expect(percentEncodedComponent("e\u{301}") == "e%CC%81")
    #expect(percentEncodedComponent("") == "")
}

// MARK: The sheet's list and opening a row

@Test func anEmptyOrBlankSelectionHasNoLinks() {
    #expect(ExternalSourceLink.links(for: .chinese, selectedText: "").isEmpty)
    #expect(ExternalSourceLink.links(for: .chinese, selectedText: " \n").isEmpty)
    #expect(ExternalSourceLink.links(for: .chinese, selectedText: "神") == ExternalSourceLink.links(for: .chinese, query: "神"))
}

/// Records the system calls `open(canOpen:open:)` makes, in order.
@MainActor private final class FakeSystem {
    var openable: Set<URL> = []
    var opens: Set<URL> = []
    var calls: [String] = []

    func canOpen(_ url: URL) -> Bool { calls.append("can \(url.scheme ?? "")"); return openable.contains(url) }
    func open(_ url: URL) async -> Bool { calls.append("open \(url.scheme ?? "")"); return opens.contains(url) }
}

private func pleco() throws -> ExternalSourceLink { try #require(ExternalSourceLink.links(for: .chinese, query: "神").first) }

@MainActor @Test func plecoOpensWhenInstalled() async throws {
    let link = try pleco()
    let system = FakeSystem()
    system.openable = [link.url]
    system.opens = [link.url]
    #expect(await link.open(canOpen: system.canOpen, open: system.open) == link.url)
    #expect(system.calls == ["can plecoapi", "open plecoapi"])
}

/// Not installed: `canOpenURL` says no, so the Pleco address is never tried.
@MainActor @Test func mdbgOpensWhenPlecoIsMissing() async throws {
    let link = try pleco()
    let system = FakeSystem()
    system.opens = [try #require(link.fallbackURL)]
    #expect(await link.open(canOpen: system.canOpen, open: system.open) == link.fallbackURL)
    #expect(system.calls == ["can plecoapi", "open https"])
}

/// Flutter falls back when the open itself fails, too.
@MainActor @Test func mdbgOpensWhenOpeningPlecoFails() async throws {
    let link = try pleco()
    let system = FakeSystem()
    system.openable = [link.url]
    system.opens = [try #require(link.fallbackURL)]
    #expect(await link.open(canOpen: system.canOpen, open: system.open) == link.fallbackURL)
    #expect(system.calls == ["can plecoapi", "open plecoapi", "open https"])
}

/// A web row has no fallback: if Safari cannot take it, nothing else opens.
@MainActor @Test func aWebRowWithoutFallbackOpensOnlyItself() async throws {
    let wiktionary = try #require(ExternalSourceLink.links(for: .chinese, query: "神").first { $0.label == "Wiktionary" })
    let system = FakeSystem()
    system.openable = [wiktionary.url]
    #expect(await wiktionary.open(canOpen: system.canOpen, open: system.open) == nil)
    #expect(system.calls == ["can https", "open https"])
}

// MARK: Which addresses open in the app's Safari sheet

/// `SFSafariViewController` raises an exception for a non-web address, so the gate is tested
/// without any UI: web addresses go in-app, everything else goes to the system.
@Test(arguments: [
    "https://en.wiktionary.org/wiki/%E7%A5%9E",
    "http://example.com/page",
    "HTTPS://en.wiktionary.org/wiki/x",
    "Http://example.com",
]) func webAddressesOpenInApp(_ address: String) throws {
    #expect(ExternalSourceLink.opensInApp(try #require(URL(string: address))))
}

@Test(arguments: [
    "plecoapi://x-callback-url/s?q=%E7%A5%9E",
    "mailto:someone@example.com",
    "tel:+15555550123",
    "ftp://example.com/file",
    "file:///etc/hosts",
    "javascript:alert(1)",
    "www.mdbg.net/chinese/dictionary",
    "/chinese/dictionary",
    "https://",
    "https:/path-only",
]) func otherAddressesStayWithTheSystem(_ address: String) throws {
    let url = try #require(URL(string: address))
    #expect(!ExternalSourceLink.opensInApp(url))
}

/// The rows as built: Wiktionary, MDBG and Pleco's MDBG fallback open in the app; Pleco
/// itself never does, so installed Pleco still opens Pleco.
@Test func onlyPlecoLeavesTheApp() throws {
    let links = ExternalSourceLink.links(for: .chinese, query: "神")
    for link in links {
        #expect(ExternalSourceLink.opensInApp(link.url) == (link.label != "Pleco"))
    }
    let pleco = try #require(links.first { $0.label == "Pleco" })
    #expect(ExternalSourceLink.opensInApp(try #require(pleco.fallbackURL)))
}
