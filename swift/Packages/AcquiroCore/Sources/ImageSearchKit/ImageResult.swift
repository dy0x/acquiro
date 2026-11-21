import Foundation

/// Where a picture was found. The sheet names it under the picture, so a reader knows whose
/// page "View source" opens.
public enum ImageProvider: String, Sendable, Equatable, CaseIterable {
    case bing
    case wikipedia
    case commons

    public var displayName: String {
        switch self {
        case .bing: "Bing"
        case .wikipedia: "Wikipedia"
        case .commons: "Wikimedia Commons"
        }
    }
}

/// One picture: a small one for the grid, the full one for the viewer, and the page it
/// came from. Every address is `http` or `https` with a host and no user name.
public struct ImageResult: Sendable, Equatable, Identifiable {
    public let title: String
    public let thumbnailURL: URL
    public let imageURL: URL
    public let sourceURL: URL
    public let provider: ImageProvider

    public var id: URL { imageURL }

    public init(title: String, thumbnailURL: URL, imageURL: URL, sourceURL: URL, provider: ImageProvider) {
        self.title = title
        self.thumbnailURL = thumbnailURL
        self.imageURL = imageURL
        self.sourceURL = sourceURL
        self.provider = provider
    }

    /// The source page's site, without `www.`, for the line under the picture.
    public var sourceHost: String {
        let host = sourceURL.host() ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// What to search for, and how strictly. A query the on-device model planned is a short
/// description of a picture, so Commons matches its keywords loosely and reads file
/// descriptions too. A query from the dictionary meaning is searched as a phrase and must
/// appear in a Commons file's name. Flutter's `plannedQuery` and `query`.
public struct ImageSearchQuery: Sendable, Hashable {
    public enum Kind: Sendable, Hashable { case planned, dictionary }

    public let text: String
    public let kind: Kind

    public init(_ text: String, kind: Kind) {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.kind = kind
    }
}
