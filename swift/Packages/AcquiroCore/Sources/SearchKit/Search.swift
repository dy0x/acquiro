import Foundation
import BibleKit
import LibraryKit

public struct SearchHit: Sendable, Equatable {
    public static func == (a: Self, b: Self) -> Bool {
        a.version == b.version && a.verse.reference == b.verse.reference && a.verse.text == b.verse.text && a.ranges == b.ranges
    }

    public let version: BibleVersion
    public let verse: Verse
    /// Matches in `verse.text` as UTF-16 offsets, ready for `NSRange`. They are in order,
    /// never overlap, and never split a surrogate pair.
    public let ranges: [Range<Int>]

    public var text: String { verse.text }
    public var nsRanges: [NSRange] { ranges.map { NSRange(location: $0.lowerBound, length: $0.count) } }
}

public struct SearchResult: Sendable, Equatable, Identifiable {
    public let reference: VerseReference
    public let reading: SearchHit?
    public let english: SearchHit?
    public var id: VerseReference { reference }
}

public struct SearchResults: Sendable, Equatable {
    /// The query as typed. It is not trimmed: `"God "` searches for the trailing space too.
    public let query: String
    /// Reading-Bible matches in canonical order, then English-only matches in canonical order.
    public let results: [SearchResult]
    /// How many verses matched in each Bible before merging, each at most `SearchIndex.matchLimit`.
    public let readingMatchCount: Int
    public let englishMatchCount: Int
    /// The passage the query names, shown above the text matches as Go to.
    public let goTo: PassageTarget?
    /// Either Bible had more matches than the limit, so `results` is not every match.
    public let isCapped: Bool

    /// No text matches and no Go to.
    public var isEmpty: Bool { results.isEmpty && goTo == nil }
    public static func empty(query: String) -> Self {
        Self(query: query, results: [], readingMatchCount: 0, englishMatchCount: 0, goTo: nil, isCapped: false)
    }
}

public enum Search {
    /// Searches both Bibles of `index`. Pure and synchronous; an empty query finds nothing.
    public static func run(_ query: String, in index: SearchIndex) -> SearchResults {
        let needle = FoldedText(query).units
        guard !needle.isEmpty else { return .empty(query: query) }
        let limit = SearchIndex.matchLimit
        let readingFound = index.reading.matches(needle, limit: limit + 1)
        let englishFound = index.english?.matches(needle, limit: limit + 1) ?? []
        let readingHits = readingFound.prefix(limit)
        let englishHits = englishFound.prefix(limit)

        var order: [VerseReference] = []
        var merged: [VerseReference: (reading: SearchHit?, english: SearchHit?)] = [:]
        order.reserveCapacity(readingHits.count + englishHits.count)
        for verse in readingHits {
            let hit = index.reading.hit(at: verse, needle: needle)
            order.append(hit.verse.reference)
            merged[hit.verse.reference] = (hit, nil)
        }
        if let english = index.english {
            for verse in englishHits {
                let hit = english.hit(at: verse, needle: needle)
                let key = hit.verse.reference
                if merged[key] == nil { order.append(key); merged[key] = (nil, hit) }
                else { merged[key]?.english = hit }
            }
        }
        return SearchResults(
            query: query,
            results: order.map { SearchResult(reference: $0, reading: merged[$0]?.reading, english: merged[$0]?.english) },
            readingMatchCount: readingHits.count,
            englishMatchCount: englishHits.count,
            goTo: PassageTarget.recognise(query, in: index.readingBible)
                .flatMap { index.searches($0.chapter.book) ? $0 : nil },
            isCapped: readingFound.count > limit || englishFound.count > limit)
    }

    /// Where `query` occurs in `text`, as UTF-16 ranges of `text`, for text that is not in an
    /// index, such as a verse the reader is showing.
    public static func matchRanges(in text: String, query: String) -> [Range<Int>] {
        let needle = FoldedText(query).units
        guard !needle.isEmpty else { return [] }
        let folded = FoldedText(text)
        return SearchKit.matchRanges(of: needle, in: folded.units[...], offsets: folded.offsets)
    }
}

/// The reader highlights a query only in the verse the user tapped in the results, not in
/// the rest of the chapter. References are compared in full.
public struct SearchMatchScope: Sendable, Equatable {
    public let query: String
    public let verse: VerseReference
    public init(query: String, verse: VerseReference) { self.query = query; self.verse = verse }

    /// Highlight ranges in `text`, which is the text of `reference`; empty outside the scope.
    public func ranges(in text: String, of reference: VerseReference) -> [Range<Int>] {
        reference == verse ? Search.matchRanges(in: text, query: query) : []
    }

    /// Highlight ranges in `line`, the English shown under the reading verse `reference`, where
    /// search looked for the query (see `SearchIndex`): the chosen version's line, or the fallback
    /// filling in the Deuterocanon. A renumbered line, and a fallback line in the 66 books, are
    /// not searched, so they get none.
    public func ranges(in line: EnglishLine, of reference: VerseReference) -> [Range<Int>] {
        guard !line.isRenumbered,
              !line.isFallback || SearchIndex.searchesFallback(in: reference.chapter.book) else { return [] }
        return ranges(in: line.text, of: reference)
    }
}
