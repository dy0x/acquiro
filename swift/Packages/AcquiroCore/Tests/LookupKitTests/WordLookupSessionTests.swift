import BibleKit
@testable import DictionaryKit
import Foundation
import ListenKit
import LookupKit
import Testing

private func chapter() throws -> Chapter {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.flatMap { book in
                ["神，爱龘", "天地"].enumerated().map { index, text in
                    ParsedVerse(book: book, chapter: 1, number: index + 1, rawText: text, text: text)
                }
            }
        }
    }
    return try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters.first)
}

private func segments(_ text: String) -> SegmentedText {
    var offset = 0
    let tokens = text.map { character -> LookupToken in
        let value = String(character)
        let range = offset..<(offset + value.utf16.count)
        offset = range.upperBound
        let entry: DictionaryEntry? = ["，", "龘"].contains(value) ? nil : try! JSONDecoder().decode(
            DictionaryEntry.self,
            from: Data("{\"term\":\"\(value)\",\"senses\":[{\"reading\":\"\",\"glosses\":[\"fixture\"]}],\"frequencies\":[]}".utf8))
        return LookupToken(range: range, wordRange: value == "，" ? range.lowerBound..<range.lowerBound : range, entry: entry)
    }
    return SegmentedText(text: text, tokens: tokens)
}

@MainActor private final class DelayedDictionary {
    var waiting: [String: CheckedContinuation<SegmentedText?, Never>] = [:]
    var calls = 0
    var delayed = true
    func segment(_ text: String) async -> SegmentedText? {
        calls += 1
        if !delayed { return segments(text) }
        return await withCheckedContinuation { waiting[text] = $0 }
    }
    func finish(_ text: String, failing: Bool = false) {
        waiting.removeValue(forKey: text)?.resume(returning: failing ? nil : segments(text))
    }
}

/// A point over view index `index`, measured the way the text view measures it.
@MainActor private func at(_ index: Int, windowY: Double = 100) -> LookupPoint {
    LookupPoint(window: (y: windowY, height: 1000), characterIndex: { index },
                wordIndex: { ranges in ranges.firstIndex { $0.contains(index) } })
}

@MainActor private func until(_ condition: () -> Bool) async throws {
    for _ in 0..<10000 {
        if condition() { return }
        await Task.yield()
    }
    try #require(condition(), "Expected lookup work did not reach its checkpoint")
}

private func lookingUp(_ tap: LookupTap) throws -> Task<Void, Never> {
    guard case .lookingUp(let work) = tap else { throw LookupTapError.notLookingUp }
    return work
}

private enum LookupTapError: Error { case notLookingUp }

@Suite @MainActor struct WordLookupSessionTests {
    @Test(arguments: ["dismiss", "binding", "suspend", "chapter"])
    func obsoleteTapCannotSelect(action: String) async throws {
        let chapter = try chapter()
        let verse = chapter.verses[0]
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let work = try lookingUp(session.tap(.verse(verse, in: chapter), at: at(0), segmented: nil, dictionaryReady: true))
        try await until { dictionary.waiting[verse.text] != nil }
        switch action {
        case "dismiss": session.dismiss()
        case "binding": session.isPresented = false
        case "suspend": session.suspended = true
        default: session.clear()
        }
        dictionary.finish(verse.text)
        await work.value
        #expect(session.selection == nil)
        #expect(!session.isPresented)
    }

    @Test func dismissalBeforeLookupTaskStartsStillWins() async throws {
        let verse = try chapter().verses[0]
        let session = WordLookupSession(segment: { segments($0) })
        let work = try lookingUp(session.tap(.verse(verse, in: nil), at: at(0), segmented: nil, dictionaryReady: true))
        session.dismiss()
        await work.value
        #expect(session.selection == nil)
    }

    @Test func newerTapWinsAndSharesSegmentation() async throws {
        let verse = try chapter().verses[0]
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let first = try lookingUp(session.tap(.verse(verse, in: nil), at: at(0), segmented: nil, dictionaryReady: true))
        try await until { dictionary.waiting[verse.text] != nil }
        let second = try lookingUp(session.tap(.verse(verse, in: nil), at: at(2), segmented: nil, dictionaryReady: true))
        dictionary.finish(verse.text)
        await first.value
        await second.value
        #expect(session.selection?.text == "爱")
        #expect(dictionary.calls == 1)
        #expect(session.isPresented)
    }

    @Test func accessibilitySelectionSupersedesWaitingTap() async throws {
        let verse = try chapter().verses[0]
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let first = try lookingUp(session.tap(.verse(verse, in: nil), at: at(0), segmented: nil, dictionaryReady: true))
        try await until { dictionary.waiting[verse.text] != nil }
        session.lookUp(token: 2, in: .verse(verse, in: nil), segmented: segments(verse.text))
        dictionary.finish(verse.text)
        await first.value
        #expect(session.selection?.text == "爱")
    }

    @Test func navigationCrossesVersesAndSkipsUnknownWordsAfterEviction() async throws {
        let chapter = try chapter()
        var calls = 0
        let session = WordLookupSession(cacheLimit: 0, segment: { calls += 1; return segments($0) })
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: segments(chapter.verses[0].text))
        try await until { session.canSelectNext && calls == 2 }
        #expect(!session.canSelectPrevious)
        #expect(await session.step(by: 1).value?.text == "爱")
        #expect(await session.step(by: 1).value?.text == "天")
        #expect(session.selection?.verse == chapter.verses[1].reference)
        #expect(await session.step(by: 1).value?.text == "地")
        #expect(!session.canSelectNext)
        #expect(await session.step(by: -1).value?.text == "天")
        #expect(calls > 2)
    }

    @Test func steppingIntoAnotherVerseRevealsIt() async throws {
        let chapter = try chapter()
        let session = WordLookupSession(segment: { segments($0) })
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: segments(chapter.verses[0].text))
        try await until { session.canSelectNext }
        #expect(await session.step(by: 1).value?.text == "爱")
        #expect(session.reveal == nil)
        #expect(await session.step(by: 1).value?.text == "天")
        #expect(session.reveal?.source == .verse(chapter.verses[1].reference))
    }

    @Test func transcriptWordDoesNotStepThroughTheReadersChapterAndLeavesItIntact() async throws {
        let chapter = try chapter()
        let session = WordLookupSession(segment: { segments($0) })
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: segments(chapter.verses[0].text))
        try await until { session.canSelectNext }

        let passage = TranscriptSegment(id: "s1", text: "天地", startMs: 0, endMs: 1000, isFinal: true)!
        session.lookUp(token: 0, in: .passage(passage, session: UUID(), sessionTitle: ""), segmented: segments(passage.text))
        #expect(!session.canSelectPrevious)
        #expect(!session.canSelectNext)
        #expect(await session.step(by: 1).value == nil)
        #expect(session.selection?.text == "天")

        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: segments(chapter.verses[0].text))
        #expect(session.canSelectNext)
        #expect(await session.step(by: 1).value?.text == "爱")
    }

    @Test func passageTapSelectsUnlessDismissedWhileSegmenting() async throws {
        let passage = TranscriptSegment(id: "s1", text: "天地", startMs: 0, endMs: 1000, isFinal: true)!
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let text = LookupText.passage(passage, session: UUID(), sessionTitle: "")
        let stale = try lookingUp(session.tap(text, at: at(1), segmented: nil, dictionaryReady: true))
        try await until { dictionary.waiting[passage.text] != nil }
        session.dismiss()
        dictionary.finish(passage.text)
        await stale.value
        #expect(session.selection == nil)

        await (try lookingUp(session.tap(text, at: at(1), segmented: nil, dictionaryReady: true))).value
        #expect(session.selection?.text == "地")
        #expect(session.selection?.context == "天地")
        #expect(session.isPresented)
    }

    @Test func passagesShareSegmentationByText() async throws {
        var calls = 0
        let session = WordLookupSession(segment: { calls += 1; return segments($0) })
        let id = UUID()
        func passage(_ text: String) -> LookupText {
            .passage(TranscriptSegment(id: "s1", text: text, startMs: 0, endMs: 1000, isFinal: false)!, session: id, sessionTitle: "")
        }
        #expect(await session.segmented(passage("天地"))?.tokens.count == 2)
        #expect(await session.segmented(passage("天地"))?.tokens.count == 2)
        #expect(await session.segmented(passage("天地人"))?.tokens.count == 3)
        #expect(calls == 2)
    }

    @Test func waitingStepCannotUndoDismissalAndRepeatedStepIsIgnored() async throws {
        let chapter = try chapter()
        let dictionary = DelayedDictionary()
        dictionary.delayed = false
        let session = WordLookupSession(cacheLimit: 0, segment: dictionary.segment)
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: segments(chapter.verses[0].text))
        try await until { session.canSelectNext }
        let other = try #require(chapter.verses.last)
        _ = await session.segmented(.verse(other, in: chapter))
        dictionary.delayed = true
        let step = session.step(by: 1)
        try await until { dictionary.waiting[chapter.verses[0].text] != nil }
        #expect(await session.step(by: 1).value == nil)
        session.dismiss()
        dictionary.finish(chapter.verses[0].text)
        #expect(await step.value == nil)
        #expect(session.selection?.text == "神")
        #expect(!session.isPresented)
    }

    @Test func failedSegmentationCanBeRetriedAndCancelledLookupCannotSelect() async throws {
        let verse = try chapter().verses[0]
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let first = try lookingUp(session.tap(.verse(verse, in: nil), at: at(0), segmented: nil, dictionaryReady: true))
        try await until { dictionary.waiting[verse.text] != nil }
        dictionary.finish(verse.text, failing: true)
        await first.value
        #expect(session.selection == nil)
        let retry = try lookingUp(session.tap(.verse(verse, in: nil), at: at(0), segmented: nil, dictionaryReady: true))
        try await until { dictionary.waiting[verse.text] != nil }
        retry.cancel()
        dictionary.finish(verse.text)
        await retry.value
        #expect(dictionary.calls == 2)
        #expect(session.selection == nil)
    }
    /// Unpunctuated speech grows one long line whose text keeps changing; the final text's
    /// segmentation must survive a slower request for an earlier provisional text.
    @Test func growingLineKeepsItsNewestSegmentation() async throws {
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let id = UUID()
        func passage(_ text: String, isFinal: Bool = false) -> LookupText {
            .passage(TranscriptSegment(id: "s1", text: text, startMs: 0, endMs: 1000, isFinal: isFinal)!, session: id, sessionTitle: "")
        }
        let line = LineSegmentation()
        let first = Task { await line.update(passage("天地"), segment: session.segmented) }
        try await until { dictionary.waiting["天地"] != nil }
        dictionary.finish("天地")
        await first.value
        #expect(line.segmented(for: "天地")?.tokens.count == 2)

        let provisional = Task { await line.update(passage("天地人"), segment: session.segmented) }
        try await until { dictionary.waiting["天地人"] != nil }
        let final = Task { await line.update(passage("天地人神", isFinal: true), segment: session.segmented) }
        try await until { dictionary.waiting["天地人神"] != nil }
        dictionary.finish("天地人神")
        await final.value
        dictionary.finish("天地人")
        await provisional.value
        #expect(line.segmented(for: "天地人神")?.tokens.count == 4)
        #expect(line.segmented(for: "天地人") == nil)

        let scrolledBack = LineSegmentation()
        await scrolledBack.update(passage("天地人神", isFinal: true), segment: session.segmented)
        #expect(scrolledBack.segmented(for: "天地人神")?.tokens.count == 4)
        #expect(dictionary.calls == 3)
    }
}
