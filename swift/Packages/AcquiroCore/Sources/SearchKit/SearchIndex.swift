import Foundation
import BibleKit
import LibraryKit

/// What the Flutter app's search does, and so what this does: a literal, case-insensitive
/// substring match of the query against verse text, once in the reading Bible and once in
/// the English Bible. Straight quotes in the query match curly quotes in the text. There is
/// no book-name, reference or pinyin matching in the Flutter search, so there is none here.
///
/// The index is built once, off the main thread, and is immutable afterwards:
///
///     let index = await Task.detached { SearchIndex(reading: cuv, english: bsb) }.value
///     let results = Search.run(text, in: index)
///
/// Each Bible's verses are folded once into one contiguous UTF-16 buffer. A keystroke then
/// scans that buffer without allocating a folded copy of any verse.
public struct SearchIndex: Sendable {
    /// Flutter's `BibleRepository.search` stops at 300 matches per Bible.
    public static let matchLimit = 300

    let reading: Corpus
    let english: Corpus?

    public init(reading: Bible, english: Bible? = nil) {
        self.reading = Corpus(reading)
        self.english = english.map(Corpus.init)
    }

    /// One Bible, flattened in canonical order (book, chapter, verse).
    struct Corpus: Sendable {
        let version: BibleVersion
        let verses: [Verse]
        /// Every verse's folded UTF-16, back to back. Verse `i` is `folded[starts[i]..<starts[i + 1]]`.
        let folded: [UInt16]
        let starts: [Int]
        /// Folding can lengthen a verse (`İ` lowercases to two units). For those few verses,
        /// `offsets[i]` maps each folded unit to the original unit it came from, plus the
        /// original length at the end, so highlight ranges stay valid in the original text.
        let offsets: [Int: [Int]]

        init(_ bible: Bible) {
            version = bible.version
            let flat = bible.books.flatMap { $0.chapters.flatMap(\.verses) }
            var folded: [UInt16] = []
            var starts: [Int] = []
            var offsets: [Int: [Int]] = [:]
            starts.reserveCapacity(flat.count + 1)
            folded.reserveCapacity(flat.reduce(0) { $0 + $1.text.utf16.count })
            for (index, verse) in flat.enumerated() {
                starts.append(folded.count)
                let unit = FoldedText(verse.text)
                folded.append(contentsOf: unit.units)
                if let map = unit.offsets { offsets[index] = map }
            }
            starts.append(folded.count)
            self.verses = flat
            self.folded = folded
            self.starts = starts
            self.offsets = offsets
        }

        /// Verse indices whose folded text contains `needle`, in canonical order.
        func matches(_ needle: [UInt16], limit: Int) -> [Int] {
            guard !needle.isEmpty else { return [] }
            var result: [Int] = []
            folded.withUnsafeBufferPointer { text in
                needle.withUnsafeBufferPointer { needle in
                    for index in 0..<verses.count {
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
            let verse = verses[index]
            let slice = folded[starts[index]..<starts[index + 1]]
            let ranges = matchRanges(of: needle, in: slice, offsets: offsets[index])
            return SearchHit(version: version, verse: verse, ranges: ranges)
        }
    }
}

/// A verse's text lowercased and quote-folded by the one rule the app uses for search
/// history, as UTF-16, with a position map when folding changed its length.
struct FoldedText {
    let units: [UInt16]
    let offsets: [Int]?

    init(_ text: String) {
        units = Array(SearchHistory.fold(text).utf16)
        let originalLength = text.utf16.count
        guard units.count != originalLength else { offsets = nil; return }
        // Folding is per scalar, so fold each scalar again to learn where it landed.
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

/// Index of the first occurrence of `needle` in `text[start..<end]`, comparing UTF-16 units
/// exactly as Dart's `String.indexOf` does (no Unicode normalisation).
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

/// Non-overlapping matches of `needle` in a folded verse, as UTF-16 ranges of the original
/// text. Matching resumes after each match, as in Flutter's `searchMatchRanges`.
func matchRanges(of needle: [UInt16], in folded: ArraySlice<UInt16>, offsets: [Int]?) -> [Range<Int>] {
    guard !needle.isEmpty else { return [] }
    var ranges: [Range<Int>] = []
    folded.withUnsafeBufferPointer { text in
        needle.withUnsafeBufferPointer { needle in
            var from = 0
            while let at = firstMatch(needle, in: text, from: from, to: text.count) {
                let end = at + needle.count
                if let offsets {
                    // A match that begins or ends inside one scalar's expansion covers that whole scalar.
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
