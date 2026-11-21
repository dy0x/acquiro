import Foundation

/// The language whose "External sources" list is wanted. Only Chinese is built; Greek and
/// Latin add a case and a branch in `ExternalSourceLink.links(for:query:)`, which Flutter
/// already has (`external_dictionary_links.dart`).
public enum ExternalSourceLanguage: Sendable, Equatable {
    case chinese
}

/// One row of the definition panel's "External sources" list: a site or app that can look
/// the selected word up.
///
/// Opening follows Flutter's `_launch`: if `url` can be opened (for Pleco that means the app
/// is installed and `plecoapi` is in `LSApplicationQueriesSchemes`), open it. If it cannot,
/// or opening fails, open `fallbackURL` when there is one. Rows without a fallback are plain
/// web links. Web addresses open in the app's own Safari sheet (`opensInApp`); only Pleco
/// leaves the app.
public struct ExternalSourceLink: Equatable, Sendable {
    public let label: String
    /// Flutter's explicit subtitle. Only Pleco has one ("Open in Pleco").
    public let subtitle: String?
    public let url: URL
    public let fallbackURL: URL?

    /// The line shown under the label: the explicit subtitle, otherwise the site's host
    /// without a leading `www.`, not the full lookup address.
    public var displaySubtitle: String {
        if let subtitle { return subtitle }
        let host = url.host(percentEncoded: false) ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The scheme the app must list in `LSApplicationQueriesSchemes` to ask whether Pleco is
    /// installed.
    public static let plecoScheme = "plecoapi"

    /// The rows for `query` in Flutter's order. `query` is the selected text, used as given:
    /// like Flutter, an empty string still produces links. The sheet uses `links(for:selectedText:)`.
    public static func links(for language: ExternalSourceLanguage, query: String) -> [ExternalSourceLink] {
        let q = percentEncodedComponent(query)
        switch language {
        case .chinese:
            let mdbg = "https://www.mdbg.net/chinese/dictionary?page=worddict&wdrst=0&wdqb=\(q)"
            return [
                ExternalSourceLink(label: "Pleco", subtitle: "Open in Pleco", url: "\(plecoScheme)://x-callback-url/s?q=\(q)", fallbackURL: mdbg),
                ExternalSourceLink(label: "Wiktionary", subtitle: nil, url: "https://en.wiktionary.org/wiki/\(q)", fallbackURL: nil),
                ExternalSourceLink(label: "MDBG", subtitle: nil, url: mdbg, fallbackURL: nil),
            ].compactMap { $0 }
        }
    }

    /// The rows the definition sheet lists for the selected text: none for an empty or
    /// blank selection, which would otherwise look up nothing on each site.
    public static func links(for language: ExternalSourceLanguage, selectedText: String) -> [ExternalSourceLink] {
        guard selectedText.contains(where: { !$0.isWhitespace }) else { return [] }
        return links(for: language, query: selectedText)
    }

    /// Whether the app shows `url` in its own Safari sheet rather than handing it to the
    /// system. `SFSafariViewController` takes only `http` and `https` addresses with a host and
    /// raises an exception for anything else, so this is the one gate in front of it: Pleco's
    /// `plecoapi://` address, other schemes and addresses with no scheme go to the system's
    /// `open` as before. The scheme is compared without regard to case, which URL parsing
    /// preserves (`HTTPS://` stays `HTTPS`).
    public static func opensInApp(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return !(url.host(percentEncoded: false) ?? "").isEmpty
    }

    /// Flutter's `_launch`: open `url` if it can be opened and the open succeeds; otherwise
    /// open `fallbackURL`, if there is one. Returns the address it ended on, or nil when
    /// nothing opened. The two calls are the system's, passed in so the order can be tested.
    @discardableResult
    public func open(canOpen: (URL) -> Bool, open: (URL) async -> Bool,
                     isolation: isolated (any Actor)? = #isolation) async -> URL? {
        if canOpen(url), await open(url) { return url }
        guard let fallbackURL else { return nil }
        return await open(fallbackURL) ? fallbackURL : nil
    }

    private init?(label: String, subtitle: String?, url: String, fallbackURL: String?) {
        guard let primary = URL(string: url) else { return nil }
        var fallback: URL?
        if let fallbackURL {
            guard let parsed = URL(string: fallbackURL) else { return nil }
            fallback = parsed
        }
        self.label = label
        self.subtitle = subtitle
        self.url = primary
        self.fallbackURL = fallback
    }
}

/// Percent-encodes `text` as Dart's `Uri.encodeComponent` does: UTF-8 bytes, with only
/// `A-Z a-z 0-9 - _ . ! ~ * ' ( )` left as they are and every other byte as `%XX` in capitals.
/// `addingPercentEncoding` cannot give this: its stock sets leave `/ ? & = : ; , @ + $ #`
/// readable or differ on `!*'()`, so the allowed set is spelled out here.
func percentEncodedComponent(_ text: String) -> String {
    let hex = Array("0123456789ABCDEF")
    var result = ""
    for byte in text.utf8 {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"),
             UInt8(ascii: "-"), UInt8(ascii: "_"), UInt8(ascii: "."), UInt8(ascii: "!"), UInt8(ascii: "~"),
             UInt8(ascii: "*"), UInt8(ascii: "'"), UInt8(ascii: "("), UInt8(ascii: ")"):
            result.unicodeScalars.append(Unicode.Scalar(byte))
        default:
            result.append("%")
            result.append(hex[Int(byte >> 4)])
            result.append(hex[Int(byte & 0xF)])
        }
    }
    return result
}
