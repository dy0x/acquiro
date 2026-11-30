import BibleKit
@testable import DictionaryKit
import Foundation
import ListenKit
@testable import LookupKit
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

/// A point over view index `index`, measured the way the text view measures it.
@MainActor private func at(_ index: Int, windowY: Double = 100) -> LookupPoint {
    LookupPoint(window: (y: windowY, height: 1000), characterIndex: { index },
                wordIndex: { ranges in ranges.firstIndex { $0.contains(index) } })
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
        let session = WordLookupSession(segment: { fixtureSegments($0) })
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
        session.lookUp(token: 2, in: .verse(verse, in: nil), segmented: fixtureSegments(verse.text))
        dictionary.finish(verse.text)
        await first.value
        #expect(session.selection?.text == "爱")
    }

    @Test func navigationCrossesVersesAndSkipsUnknownWordsAfterEviction() async throws {
        let chapter = try chapter()
        var calls = 0
        let session = WordLookupSession(cacheLimit: 0, segment: { calls += 1; return fixtureSegments($0) })
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: fixtureSegments(chapter.verses[0].text))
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
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: fixtureSegments(chapter.verses[0].text))
        try await until { session.canSelectNext }
        #expect(await session.step(by: 1).value?.text == "爱")
        #expect(session.reveal == nil)
        #expect(await session.step(by: 1).value?.text == "天")
        #expect(session.reveal?.source == .verse(chapter.verses[1].reference))
    }

    @Test func transcriptWordDoesNotStepThroughTheReadersChapterAndLeavesItIntact() async throws {
        let chapter = try chapter()
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: fixtureSegments(chapter.verses[0].text))
        try await until { session.canSelectNext }

        let passage = TranscriptSegment(id: "s1", text: "天地", startMs: 0, endMs: 1000, isFinal: true)!
        session.lookUp(token: 0, in: .passage(passage, session: UUID(), sessionTitle: ""), segmented: fixtureSegments(passage.text))
        #expect(!session.canSelectPrevious)
        #expect(!session.canSelectNext)
        #expect(await session.step(by: 1).value == nil)
        #expect(session.selection?.text == "天")

        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: fixtureSegments(chapter.verses[0].text))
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
        let session = WordLookupSession(segment: { calls += 1; return fixtureSegments($0) })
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
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: fixtureSegments(chapter.verses[0].text))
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
    @Test func transcriptStepsAcrossLinesSkippingUnknownWords() async throws {
        let transcript = Transcript(["神，爱龘人", "天地山"])
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        transcript.show(in: session)
        session.lookUp(token: 0, in: transcript.text(0), segmented: fixtureSegments(transcript.lines[0].segment.text))
        #expect(session.canStep)
        try await until { session.canSelectNext }
        #expect(!session.canSelectPrevious)
        #expect(await session.step(by: 1).value?.text == "爱")
        let sameLine = await session.step(by: 1).value
        #expect(sameLine?.text == "人")
        #expect(session.reveal?.source == sameLine?.source)
        let crossed = await session.step(by: 1).value
        #expect(crossed?.text == "天")
        #expect(crossed?.transcriptPassage?.passageID == transcript.lines[1].segment.id)
        #expect(session.reveal?.source == crossed?.source)
        #expect(await session.step(by: 1).value?.text == "地")
        #expect(await session.step(by: 1).value?.text == "山")
        #expect(!session.canSelectNext)
        #expect(await session.step(by: 1).value == nil)
        #expect(await session.step(by: -1).value?.text == "地")
    }

    @Test func liveTranscriptThatGrowsReenablesNext() async throws {
        var transcript = Transcript(["神，爱龘人"])
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        transcript.show(in: session)
        session.lookUp(token: 4, in: transcript.text(0), segmented: fixtureSegments(transcript.lines[0].segment.text))
        try await until { session.canSelectPrevious }
        #expect(!session.canSelectNext)

        transcript = Transcript(["神，爱龘人", "天地山"], session: transcript.session)
        transcript.show(in: session)
        try await until { session.canSelectNext }
        #expect(session.selection?.text == "人")
        #expect(await session.step(by: 1).value?.text == "天")
    }

    @Test func selectionOnARevisedLineDoesNotStep() async throws {
        var transcript = Transcript(["神，爱龘人", "天地山"])
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        transcript.show(in: session)
        session.lookUp(token: 0, in: transcript.text(1), segmented: fixtureSegments(transcript.lines[1].segment.text))
        try await until { session.canSelectNext }

        transcript = Transcript(["神，爱龘人", "山地天"], session: transcript.session)
        transcript.show(in: session)
        try await until { !session.canSelectNext && !session.canSelectPrevious }
        #expect(await session.step(by: 1).value == nil)
        #expect(session.selection?.text == "天")
    }

    /// The selected or next line is revised while the words collected before it are still being refreshed.
    @Test(arguments: [0, 1])
    func revisionDuringRefreshCannotStepToObsoleteText(revisedLine: Int) async throws {
        var transcript = Transcript(["神，爱龘人", "天地山"])
        let dictionary = DelayedDictionary()
        dictionary.delayed = false
        let session = WordLookupSession(segment: dictionary.segment)
        transcript.show(in: session)
        session.lookUp(token: 4, in: transcript.text(0), segmented: fixtureSegments(transcript.lines[0].segment.text))
        try await until { session.canSelectNext }

        dictionary.delayed = true
        var texts = ["神，爱龘人", "天地山"]
        texts[revisedLine] = revisedLine == 0 ? "神，爱龘人人" : "山地天"
        transcript = Transcript(texts, session: transcript.session)
        transcript.show(in: session)
        try await until { dictionary.waiting[texts[revisedLine]] != nil }
        #expect(await session.step(by: 1).value == nil)
        #expect(session.selection?.text == "人")
        #expect(session.selection?.context == "神，爱龘人")
    }

    /// Speech arrives while a step waits for its line to be segmented: a revision stops it, a new line does not.
    @Test(arguments: ["selected", "destination", "appended"])
    func speechDuringStepOnlyStopsItWhenItRevisesTheLines(change: String) async throws {
        var transcript = Transcript(["神，爱龘人", "天地山"])
        let dictionary = DelayedDictionary()
        dictionary.delayed = false
        let session = WordLookupSession(cacheLimit: 0, segment: dictionary.segment)
        transcript.show(in: session)
        session.lookUp(token: 4, in: transcript.text(0), segmented: fixtureSegments(transcript.lines[0].segment.text))
        try await until { session.canSelectNext }
        _ = await session.segmented(transcript.text(0))

        dictionary.delayed = true
        let step = session.step(by: 1)
        try await until { dictionary.waiting["天地山"] != nil }
        let texts = switch change {
        case "selected": ["神，爱龘人人", "天地山"]
        case "destination": ["神，爱龘人", "山地天"]
        default: ["神，爱龘人", "天地山", "山天地"]
        }
        transcript = Transcript(texts, session: transcript.session)
        transcript.show(in: session)
        dictionary.finish("天地山")
        let stepped = await step.value
        for text in dictionary.waiting.keys { dictionary.finish(text) }
        if change == "appended" {
            #expect(stepped?.text == "天")
            #expect(stepped?.context == "天地山")
        } else {
            #expect(stepped == nil)
            #expect(session.selection?.text == "人")
            #expect(session.selection?.context == "神，爱龘人")
        }
    }

    @Test func transcriptStepsLeaveTheReadersChapterIntact() async throws {
        let chapter = try chapter()
        let transcript = Transcript(["神，爱龘人", "天地山"])
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        transcript.show(in: session)
        session.lookUp(token: 0, in: .verse(chapter.verses[0], in: chapter), segmented: fixtureSegments(chapter.verses[0].text))
        try await until { session.canSelectNext }
        session.lookUp(token: 0, in: transcript.text(0), segmented: fixtureSegments(transcript.lines[0].segment.text))
        try await until { session.canSelectNext }
        #expect(await session.step(by: 1).value?.text == "爱")
        session.lookUp(token: 0, in: .verse(chapter.verses[1], in: chapter), segmented: fixtureSegments(chapter.verses[1].text))
        #expect(session.canSelectPrevious)
        #expect(await session.step(by: -1).value?.verse == chapter.verses[0].reference)
    }

    @Test func anotherTranscriptsLinesDoNotStep() async throws {
        let shown = Transcript(["神，爱龘人", "天地山"])
        let other = Transcript(["神，爱龘人", "天地山"])
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        shown.show(in: session)
        session.lookUp(token: 0, in: other.text(0), segmented: fixtureSegments(other.lines[0].segment.text))
        #expect(!session.canStep)
        #expect(await session.step(by: 1).value == nil)
        session.shownTranscript = nil
        session.lookUp(token: 0, in: shown.text(0), segmented: fixtureSegments(shown.lines[0].segment.text))
        #expect(!session.canStep)
    }
}

/// A transcript as its view shows it: final lines that are long enough to stand alone.
private struct Transcript {
    let session: UUID
    let lines: [TranscriptChunks.Line]

    init(_ texts: [String], session: UUID = UUID()) {
        self.session = session
        lines = TranscriptChunks.lines(texts.enumerated().map { index, text in
            TranscriptSegment(id: "s\(index)", text: text, startMs: index * 1000, endMs: index * 1000 + 900, isFinal: true)!
        })
    }

    func text(_ index: Int) -> LookupText { .passage(lines[index], session: session, sessionTitle: "Listening") }

    @MainActor func show(in lookup: WordLookupSession) {
        lookup.shownTranscript = LookupTranscript(lines: TranscriptLines(lines.map(\.segment)), session: session, title: "Listening")
    }
}
