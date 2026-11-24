import Foundation

enum ImageProviders {
    static let limit = 8
    static let bingByteLimit = 2 * 1024 * 1024

    /// Bing's image results page, with strict SafeSearch. The page is HTML meant for Bing's
    /// own site, not an API, so it can change or refuse; any trouble falls back to Wikimedia.
    static func bingURL(_ query: String) -> URL {
        url("www.bing.com", "/images/async", [
            ("q", query), ("mmasync", "1"), ("count", "35"), ("first", "1"), ("adlt", "strict"),
        ])
    }

    /// The pictures on a Bing page: each `<a class="iusc">` carries a JSON `m` attribute with
    /// the picture (`murl`), its thumbnail (`turl`) and the page it is on (`purl`). Only quoted
    /// attributes of anchor tags are read; scripts and other markup are never interpreted.
    /// A challenge or consent page reads as no results.
    static func bingResults(status: Int, data: Data) -> [ImageResult] {
        guard status == 200, data.count <= bingByteLimit else { return [] }
        let html = String(decoding: data, as: UTF8.self)
        let lowered = html.lowercased()
        if ["captcha", "/challenge", "verify you are human"].contains(where: lowered.contains) { return [] }
        var results: [ImageResult] = []
        var seen: Set<URL> = []
        for attributes in HTMLAnchors.attributes(in: Array(data)) {
            guard let classes = attributes["class"], classes.split(whereSeparator: \.isWhitespace).contains("iusc"),
                  let json = attributes["m"],
                  let metadata = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
                  let image = webURL(metadata["murl"]), let thumbnail = webURL(metadata["turl"]),
                  let source = webURL(metadata["purl"]), seen.insert(image).inserted else { continue }
            let title = (metadata["t"] as? String) ?? (metadata["desc"] as? String) ?? ""
            results.append(ImageResult(
                title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Image" : title,
                thumbnailURL: thumbnail, imageURL: image, sourceURL: source, provider: .bing))
            if results.count == limit { break }
        }
        return results
    }

    static func webURL(_ value: Any?) -> URL? {
        guard let text = value as? String,
              !text.unicodeScalars.contains(where: { $0.value <= 0x20 || $0.value == 0x7F || $0 == "\\" }),
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        return components.url
    }

    static func wikipediaURL(_ query: String) -> URL {
        url("en.wikipedia.org", "/w/api.php", [
            ("action", "query"), ("titles", query), ("redirects", "1"), ("prop", "pageimages|pageprops"),
            ("piprop", "thumbnail|original|name"), ("pithumbsize", "600"), ("pilicense", "free"),
            ("ppprop", "disambiguation"), ("format", "json"), ("formatversion", "2"),
        ])
    }

    static func wikipediaResults(_ body: [String: Any]) -> [ImageResult] {
        guard let pages = (body["query"] as? [String: Any])?["pages"] as? [Any] else { return [] }
        return pages.compactMap { item in
            guard let page = item as? [String: Any], page["missing"] == nil,
                  (page["pageprops"] as? [String: Any])?["disambiguation"] == nil,
                  let thumbnail = webURL((page["thumbnail"] as? [String: Any])?["source"]),
                  let original = webURL((page["original"] as? [String: Any])?["source"]),
                  let title = page["title"] as? String,
                  let name = page["pageimage"] as? String else { return nil }
            var source = URLComponents()
            source.scheme = "https"
            source.host = "en.wikipedia.org"
            source.path = "/wiki/File:" + name.replacingOccurrences(of: " ", with: "_")
            guard let sourceURL = source.url else { return nil }
            return ImageResult(title: title, thumbnailURL: thumbnail, imageURL: original, sourceURL: sourceURL, provider: .wikipedia)
        }
    }

    static func commonsURL(_ query: ImageSearchQuery) -> URL? {
        let keywords = normalize(query.text)
        guard !keywords.isEmpty else { return nil }
        let planned = query.kind == .planned
        return url("commons.wikimedia.org", "/w/api.php", [
            ("action", "query"), ("generator", "search"),
            ("gsrsearch", planned ? "\(keywords) filetype:bitmap" : "\"\(query.text)\" filetype:bitmap"),
            ("gsrnamespace", "6"), ("gsrlimit", "12"), ("prop", "imageinfo"),
            ("iiprop", planned ? "url|extmetadata" : "url"), ("iiurlwidth", "400"),
            ("format", "json"), ("origin", "*"),
        ])
    }

    static func commonsResults(_ body: [String: Any], query: ImageSearchQuery) -> [ImageResult] {
        guard let pages = (body["query"] as? [String: Any])?["pages"] as? [String: Any] else { return [] }
        let planned = query.kind == .planned
        let entries = pages.values.compactMap { $0 as? [String: Any] }
            .sorted { ($0["index"] as? Int ?? 0) < ($1["index"] as? Int ?? 0) }
        var scored: [(result: ImageResult, score: Int, order: Int)] = []
        for page in entries {
            guard let info = (page["imageinfo"] as? [Any])?.first as? [String: Any],
                  let thumbnail = webURL(info["thumburl"]), let image = webURL(info["url"]),
                  let source = webURL(info["descriptionurl"]) else { continue }
            let title = replacingFirst("File:", in: page["title"] as? String ?? "")
            var description = ""
            if let metadata = info["extmetadata"] as? [String: Any] {
                description = ["ObjectName", "ImageDescription"].map { key in
                    guard let field = metadata[key] as? [String: Any], let value = field["value"] else { return "" }
                    return value as? String ?? "\(value)"
                }.joined(separator: " ")
            }
            let evidence = planned ? "\(title) \(description)" : title
            guard planned ? matchesPlannedTopic(evidence, query.text) : matchesTopic(title, query.text) else { continue }
            let score = topicScore(title, query.text) + (planned ? matchedTokens(evidence, query.text) * 100 : 0)
            let shown = page["title"] as? String
            scored.append((ImageResult(title: shown.map { replacingFirst("File:", in: $0) } ?? "Image",
                                       thumbnailURL: thumbnail, imageURL: image, sourceURL: source, provider: .commons),
                           score, scored.count))
        }
        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }.map(\.result)
    }

    static func normalize(_ value: String) -> String {
        value.lowercased()
            .replacing(/<[^>]*>/, with: " ")
            .replacing(/&(?:#\d+|#x[0-9a-f]+|[a-z]+);/, with: " ")
            .replacing(/[^\p{L}\p{N}]+/, with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func words(_ value: String) -> [String] {
        normalize(value).split(separator: " ", omittingEmptySubsequences: false).map(String.init)
    }

    private static func tokens(_ query: String) -> [String] {
        var seen: Set<String> = []
        return words(query).filter { seen.insert($0).inserted }
    }

    private static func contains(_ words: Set<String>, _ token: String) -> Bool {
        words.contains(token) || words.contains(token + "s")
    }

    private static func matchedTokens(_ evidence: String, _ query: String) -> Int {
        let evidenceWords = Set(words(evidence))
        return tokens(query).filter { contains(evidenceWords, $0) }.count
    }

    private static func matchesTopic(_ title: String, _ query: String) -> Bool {
        guard !normalize(query).isEmpty else { return false }
        return matchedTokens(title, query) == tokens(query).count
    }

    private static func matchesPlannedTopic(_ evidence: String, _ query: String) -> Bool {
        let queryTokens = tokens(query)
        if queryTokens.count <= 2 { return matchesTopic(evidence, query) }
        guard let subject = queryTokens.last, contains(Set(words(evidence)), subject) else { return false }
        return matchedTokens(evidence, query) * 3 >= queryTokens.count * 2
    }

    private static func topicScore(_ title: String, _ query: String) -> Int {
        let normalized = normalize(title)
        let phrase = normalize(query)
        return (normalized.hasPrefix(phrase + " ") ? 100 : 0) + (normalized.contains(phrase) ? 50 : 0)
            - normalized.split(separator: " ", omittingEmptySubsequences: false).count
    }

    private static func replacingFirst(_ target: String, in value: String) -> String {
        guard let range = value.range(of: target) else { return value }
        return value.replacingCharacters(in: range, with: "")
    }

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func url(_ host: String, _ path: String, _ items: [(String, String)]) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.percentEncodedQuery = items.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")"
        }.joined(separator: "&")
        return components.url!
    }
}

enum HTMLAnchors {
    static func attributes(in bytes: [UInt8]) -> [[String: String]] {
        var anchors: [[String: String]] = []
        var index = 0
        let count = bytes.count
        while index + 2 < count {
            guard bytes[index] == UInt8(ascii: "<"), bytes[index + 1] | 0x20 == UInt8(ascii: "a"),
                  isTagNameEnd(bytes[index + 2]) else { index += 1; continue }
            var end = index + 2
            var quote: UInt8?
            while end < count {
                let byte = bytes[end]
                if let open = quote {
                    if byte == open { quote = nil }
                } else if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                    quote = byte
                } else if byte == UInt8(ascii: ">") {
                    break
                }
                end += 1
            }
            guard end < count else { break }
            anchors.append(parseAttributes(bytes[(index + 2)..<end]))
            index = end + 1
        }
        return anchors
    }

    private static func isTagNameEnd(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: ">") || byte == UInt8(ascii: "/") || isSpace(byte)
    }

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D || byte == 0x0C
    }

    private static func isNameByte(_ byte: UInt8) -> Bool {
        !isSpace(byte) && byte != UInt8(ascii: "=") && byte != UInt8(ascii: "<") && byte != UInt8(ascii: ">")
            && byte != UInt8(ascii: "/") && byte != UInt8(ascii: "\"") && byte != UInt8(ascii: "'")
    }

    private static func parseAttributes(_ tag: ArraySlice<UInt8>) -> [String: String] {
        var values: [String: String] = [:]
        var index = tag.startIndex
        let end = tag.endIndex
        while index < end {
            guard isNameByte(tag[index]) else { index += 1; continue }
            let nameStart = index
            while index < end, isNameByte(tag[index]) { index += 1 }
            let name = String(decoding: tag[nameStart..<index], as: UTF8.self).lowercased()
            var cursor = index
            while cursor < end, isSpace(tag[cursor]) { cursor += 1 }
            guard cursor < end, tag[cursor] == UInt8(ascii: "=") else { continue }
            cursor += 1
            while cursor < end, isSpace(tag[cursor]) { cursor += 1 }
            guard cursor < end, tag[cursor] == UInt8(ascii: "\"") || tag[cursor] == UInt8(ascii: "'") else {
                index = cursor
                continue
            }
            let quote = tag[cursor]
            let valueStart = cursor + 1
            var valueEnd = valueStart
            while valueEnd < end, tag[valueEnd] != quote { valueEnd += 1 }
            guard valueEnd < end else { break }
            values[name] = decodeEntities(String(decoding: tag[valueStart..<valueEnd], as: UTF8.self))
            index = valueEnd + 1
        }
        return values
    }

    static func decodeEntities(_ value: String) -> String {
        guard value.contains("&") else { return value }
        return value.replacing(/&(?:quot|apos|amp|lt|gt|#\d+|#x[0-9a-fA-F]+);/) { match in
            let entity = String(match.output)
            switch entity {
            case "&quot;": return "\""
            case "&apos;": return "'"
            case "&amp;": return "&"
            case "&lt;": return "<"
            case "&gt;": return ">"
            default:
                let hex = entity.hasPrefix("&#x")
                let digits = entity.dropFirst(hex ? 3 : 2).dropLast()
                guard let code = UInt32(digits, radix: hex ? 16 : 10), code > 0, let scalar = Unicode.Scalar(code) else {
                    return entity
                }
                return String(Character(scalar))
            }
        }
    }
}
