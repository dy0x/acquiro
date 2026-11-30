@testable import DictionaryKit
import Foundation
import Testing

/// One token per character. The comma and 龘 have no dictionary entry.
func fixtureSegments(_ text: String) -> SegmentedText {
    var offset = 0
    let tokens = text.map { character -> LookupToken in
        let value = String(character)
        let range = offset..<(offset + value.utf16.count)
        offset = range.upperBound
        let entry: DictionaryEntry? = ["，", "龘"].contains(value) ? nil : try! JSONDecoder().decode(
            DictionaryEntry.self,
            from: Data("{\"term\":\"\(value)\",\"senses\":[{\"reading\":\"shen2\",\"glosses\":[\"fixture\"]}],\"frequencies\":[]}".utf8))
        return LookupToken(range: range, wordRange: value == "，" ? range.lowerBound..<range.lowerBound : range, entry: entry)
    }
    return SegmentedText(text: text, tokens: tokens)
}

@MainActor final class DelayedDictionary {
    var waiting: [String: CheckedContinuation<SegmentedText?, Never>] = [:]
    var calls = 0
    var delayed = true
    func segment(_ text: String) async -> SegmentedText? {
        calls += 1
        if !delayed { return fixtureSegments(text) }
        return await withCheckedContinuation { waiting[text] = $0 }
    }
    func finish(_ text: String, failing: Bool = false) {
        waiting.removeValue(forKey: text)?.resume(returning: failing ? nil : fixtureSegments(text))
    }
}

@MainActor func until(_ condition: () -> Bool) async throws {
    for _ in 0..<10000 {
        if condition() { return }
        await Task.yield()
    }
    try #require(condition(), "Expected lookup work did not reach its checkpoint")
}
