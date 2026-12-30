import Foundation
import BibleKit
import LibraryKit

/// A literal, case-insensitive substring match of the query against verse text, once in the
/// reading Bible and once in the English Bible. Straight quotes in the query match curly
/// quotes in the text. A query that is a passage reference also gets a Go to target in the
/// reading Bible (see `PassageTarget`); there is no pinyin matching.
///
/// Build it once, off the main thread; it is immutable afterwards:
///
///     let index = await Task.detached { SearchIndex(reading: cuv, english: EnglishBibles(chosen: bsb)) }.value
///     let results = Search.run(text, in: index)
public struct SearchIndex: Sendable {
    public static let matchLimit = 300

    let readingBible: Bible
    let showsDeuterocanon: Bool
    let reading: Corpus
    let english: Corpus?

    /// `english`'s fallback fills in the books its chosen version lacks. Only the fallback's
    /// Deuterocanon is searched, in canon order among the chosen version's books: the KJV under
    /// the BSB. A 66-book verse the chosen version omits is not searched in the fallback.
    ///
    /// With `showingDeuterocanon` false the Deuterocanon is left out of both Bibles before
    /// matches are counted, so it takes none of the 300, and gets no Go to.
    public init(reading: Bible, english: EnglishBibles? = nil, showingDeuterocanon: Bool = true) {
        self.readingBible = reading
        self.showsDeuterocanon = showingDeuterocanon
        let isSearched = { (id: BookID) in id.isShown(showingDeuterocanon: showingDeuterocanon) }
        self.reading = Corpus(reading, keeping: { isSearched($0.reference.chapter.book) })
        self.english = english.map { english in
            let books = BookID.allCases.filter(isSearched).compactMap { id -> (Book, BibleVersion)? in
                if let book = english.chosen.book(id) { return (book, english.chosen.version) }
                guard Self.searchesFallback(in: id), let fallback = english.fallback, let book = fallback.book(id)
                else { return nil }
                return (book, fallback.version)
            }
            return Corpus(books, keeping: { Self.pairsByNumber($0.reference, reading: reading) })
        }
    }

    /// Whether `book` is searched, and so can be a Go to.
    func searches(_ book: BookID) -> Bool { book.isShown(showingDeuterocanon: showsDeuterocanon) }

    /// Whether search looked in `line`, the English shown under a reading verse in `book`: the
    /// chosen version's line, or the fallback filling in the Deuterocanon. A renumbered line, and
    /// a fallback line in the 66 books, are not searched.
    static func searches(_ line: EnglishLine, in book: BookID) -> Bool {
        !line.isRenumbered && (!line.isFallback || searchesFallback(in: book))
    }

    /// Whether the fallback English is searched in `book`: only in the Deuterocanon, which the
    /// chosen version may lack. In the 66 books the fallback is never searched.
    private static func searchesFallback(in book: BookID) -> Bool { book.isDeuterocanon }

    /// Whether an English verse shows under the reading verse of the same reference, so a match in
    /// it can open there. A mapped Deuterocanon verse is left out: it shows under another Chinese
    /// verse, or under none. So is a Deuterocanon verse the Chinese has no verse for.
    static func pairsByNumber(_ english: VerseReference, reading: Bible) -> Bool {
        guard EnglishBibles.counterpart(for: VerseLocation(english)) == .sameNumber else { return false }
        return !english.chapter.book.isDeuterocanon || reading.verse(english) != nil
    }

    struct Corpus: Sendable {
        /// A searched verse and the version its text is from.
        struct Entry: Sendable {
            let verse: Verse
            let version: BibleVersion
        }

        let entries: [Entry]
        let folded: [UInt16]
        let starts: [Int]
        /// Folding can lengthen a verse (`İ` lowercases to two units). For those few verses,
        /// `offsets[i]` maps each folded unit to the original unit it came from, plus the
        /// original length at the end, so highlight ranges stay valid in the original text.
        let offsets: [Int: [Int]]

        /// `keeping` chooses the verses that are searched.
        init(_ bible: Bible, keeping kept: (Verse) -> Bool = { _ in true }) {
            self.init(bible.books.map { ($0, bible.version) }, keeping: kept)
        }

        /// Books in the order they are searched, each with the version its text is from.
        init(_ books: [(Book, BibleVersion)], keeping kept: (Verse) -> Bool) {
            let entries = books.flatMap { book, version in
                book.chapters.flatMap(\.verses).filter(kept).map { Entry(verse: $0, version: version) }
            }
            var folded: [UInt16] = []
            var starts: [Int] = []
            var offsets: [Int: [Int]] = [:]
            starts.reserveCapacity(entries.count + 1)
            folded.reserveCapacity(entries.reduce(0) { $0 + $1.verse.text.utf16.count })
            for (index, entry) in entries.enumerated() {
                starts.append(folded.count)
                let unit = FoldedText(entry.verse.text)
                folded.append(contentsOf: unit.units)
                if let map = unit.offsets { offsets[index] = map }
            }
            starts.append(folded.count)
            self.entries = entries
            self.folded = folded
            self.starts = starts
            self.offsets = offsets
        }

        func matches(_ needle: [UInt16], limit: Int) -> [Int] {
            guard !needle.isEmpty else { return [] }
            var result: [Int] = []
            folded.withUnsafeBufferPointer { text in
                needle.withUnsafeBufferPointer { needle in
                    for index in 0..<entries.count {
                        if firstMatch(needle, in: text, from: starts[index], to: starts[index + 1]) != nil {
                            result.append(index)
                            if result.count == limit { return }
                        }
                    }
                }
            }
            return result
        }

        func hit(at index: Int, needle: [UInt16]) -> SearchHit {
            let entry = entries[index]
            let slice = folded[starts[index]..<starts[index + 1]]
            let ranges = matchRanges(of: needle, in: slice, offsets: offsets[index])
            return SearchHit(version: entry.version, verse: entry.verse, ranges: ranges)
        }
    }
}

struct FoldedText {
    let units: [UInt16]
    let offsets: [Int]?

    init(_ text: String) {
        units = Array(SearchHistory.fold(text).utf16)
        let originalLength = text.utf16.count
        guard units.count != originalLength else { offsets = nil; return }
        var map: [Int] = []
        map.reserveCapacity(units.count + 1)
        var original = 0
        for scalar in text.unicodeScalars {
            let width = String(scalar).utf16.count
            let folded = SearchHistory.fold(String(scalar)).utf16.count
            map.append(contentsOf: repeatElement(original, count: folded))
            original += width
        }
        map.append(original)
        offsets = map
    }
}

func firstMatch(_ needle: UnsafeBufferPointer<UInt16>, in text: UnsafeBufferPointer<UInt16>, from start: Int, to end: Int) -> Int? {
    let count = needle.count
    guard count > 0, end - start >= count else { return nil }
    let first = needle[0]
    let last = end - count
    var i = start
    while i <= last {
        if text[i] == first {
            var j = 1
            while j < count, text[i + j] == needle[j] { j += 1 }
            if j == count { return i }
        }
        i += 1
    }
    return nil
}

func matchRanges(of needle: [UInt16], in folded: ArraySlice<UInt16>, offsets: [Int]?) -> [Range<Int>] {
    guard !needle.isEmpty else { return [] }
    var ranges: [Range<Int>] = []
    folded.withUnsafeBufferPointer { text in
        needle.withUnsafeBufferPointer { needle in
            var from = 0
            while let at = firstMatch(needle, in: text, from: from, to: text.count) {
                let end = at + needle.count
                if let offsets {
                    var stop = end
                    while stop < offsets.count - 1, offsets[stop] == offsets[end - 1] { stop += 1 }
                    ranges.append(offsets[at]..<offsets[stop])
                } else {
                    ranges.append(at..<end)
                }
                from = end
            }
        }
    }
    return ranges
}
