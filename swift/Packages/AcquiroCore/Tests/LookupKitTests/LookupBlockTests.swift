import BibleKit
import DictionaryKit
import Foundation
import ListenKit
import LookupKit
import Testing

/// Two chapters, each with the verses "神，爱龘" and "天地".
private func chapters() throws -> [Chapter] {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.flatMap { book in
                (1...2).flatMap { chapter in
                    ["神，爱龘", "天地"].enumerated().map { index, text in
                        ParsedVerse(book: book, chapter: chapter, number: index + 1, rawText: text, text: text)
                    }
                }
            }
        }
    }
    let chapters = try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters)
    return Array(chapters.prefix(2))
}

/// A point over view index `index`, measured the way the text view measures it.
@MainActor private func at(_ index: Int) -> LookupPoint {
    LookupPoint(window: nil, characterIndex: { index }, nearestCharacterIndex: { index },
                wordIndex: { ranges in ranges.firstIndex { $0.contains(index) } })
}

/// The chapter's verses as the paragraph layout sets them: "1 神，爱龘 2 天地", the verses'
/// text starting at view indices 2 and 9.
private func paragraph(_ chapter: Chapter) throws -> [LookupText] {
    let block = try #require(ParagraphLayout.blocks(for: chapter).first)
    try #require(block.textOffsets == [2, 9])
    return block.verses.indices.map { .verse(block.verses[$0], in: chapter, offset: block.textOffsets[$0]) }
}

private func line(_ text: String, id: String = "s1", isFinal: Bool = false) -> TranscriptChunks.Line {
    TranscriptChunks.Line(segment: TranscriptSegment(id: id, text: text, startMs: 0, endMs: 1000, isFinal: isFinal)!)
}

@Suite @MainActor struct LookupBlockTests {
    private let id = UUID()

    private func passage(_ text: String, isFinal: Bool = false) -> LookupText {
        .passage(line(text, isFinal: isFinal), session: id, sessionTitle: "")
    }

    /// Unpunctuated speech grows one long line whose text keeps changing. When the final text
    /// revises it back to an earlier, cached text, the request still running for the longer
    /// provisional text must not replace it once it finishes.
    @Test func revisedLineKeepsItsNewestSegmentation() async throws {
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let block = session.block(for: [passage("天地")])
        let first = Task { await block.segment() }
        try await until { dictionary.waiting["天地"] != nil }
        dictionary.finish("天地")
        await first.value
        #expect(block.words.count == 2)

        #expect(session.block(for: [passage("天地人")]) === block)
        #expect(block.words.isEmpty)
        let provisional = Task { await block.segment() }
        try await until { dictionary.waiting["天地人"] != nil }
        #expect(session.block(for: [passage("天地", isFinal: true)]) === block)
        await block.segment()
        #expect(block.words.map(\.text) == ["天", "地"])
        dictionary.finish("天地人")
        await provisional.value
        #expect(block.words.map(\.text) == ["天", "地"])

        session.shownTranscript = nil
        let scrolledBack = session.block(for: [passage("天地", isFinal: true)])
        #expect(scrolledBack !== block)
        #expect(scrolledBack.words.count == 2)
        #expect(dictionary.calls == 2)
    }

    /// A verse or a final line never changes again, so one failed segmentation must not leave it plain.
    @Test(arguments: ["line", "verse", "paragraph"]) func failedSegmentationIsRetriedOnce(kind: String) async throws {
        let chapter = try chapters()[0]
        let texts: [LookupText] = switch kind {
        case "line": [passage("天地人", isFinal: true)]
        case "verse": [.verse(chapter.verses[1], in: chapter)]
        default: try paragraph(chapter)
        }
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let block = session.block(for: texts)
        let segmenting = Task { await block.segment() }
        for text in texts.map(\.context) {
            try await until { dictionary.waiting[text] != nil }
            dictionary.finish(text, failing: true)
            try await until { dictionary.waiting[text] != nil }
            dictionary.finish(text)
        }
        await segmenting.value
        #expect(block.words.count == texts.map { fixtureSegments($0.context).tokens.filter { $0.entry != nil }.count }.reduce(0, +))
        #expect(dictionary.calls == texts.count * 2)
    }

    @Test func paragraphFindsTheVerseUnderAPointAndDrawsItsWordsInPlace() async throws {
        let chapter = try chapters()[0]
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        let block = session.block(for: try paragraph(chapter))
        await block.segment()
        #expect(block.pinyin.map(\.range.lowerBound) == [2, 4, 9, 10])
        #expect(block.words.map(\.text) == ["神", "爱", "天", "地"])

        #expect(block.heldWord(at: at(4))?.text == "爱")
        #expect(block.tap(at: at(10), dictionaryReady: true).isHandled)
        #expect(session.selection?.text == "地")
        #expect(session.selection?.verse == chapter.verses[1].reference)
        #expect(session.selection?.range == 1..<2)
        #expect(block.highlight(of: session.selection) == 10..<11)

        block.lookUp(block.words[0])
        #expect(session.selection?.text == "神")
        #expect(block.highlight(of: session.selection) == 2..<3)

        // The second verse's number is not a word, and a missed tap closes the sheet.
        #expect(block.tap(at: at(7), dictionaryReady: true).isHandled)
        #expect(!session.isPresented)
        #expect(block.heldWord(at: at(7)) == nil)
    }

    @Test func paragraphTapBeforeSegmentationLooksUpInTheRightVerse() async throws {
        let chapter = try chapters()[0]
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        let block = session.block(for: try paragraph(chapter))
        guard case .lookingUp(let work) = block.tap(at: at(9), dictionaryReady: true) else {
            Issue.record("Expected the tap to wait for segmentation"); return
        }
        await work.value
        #expect(session.selection?.text == "天")
        #expect(session.selection?.verse == chapter.verses[1].reference)
    }

    @Test func highlightIsOnlyForTheTextAsItReadsNow() async throws {
        let chapter = try chapters()[0]
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        let shown = session.block(for: [passage("天地")])
        await shown.segment()
        shown.lookUp(shown.words[1])
        #expect(shown.highlight(of: session.selection) == 1..<2)
        #expect(session.block(for: [passage("天地人")]).highlight(of: session.selection) == nil)
        #expect(session.block(for: [.passage(line("天地", id: "s2"), session: id, sessionTitle: "")])
            .highlight(of: session.selection) == nil)

        let verse = session.block(for: [.verse(chapter.verses[0], in: chapter)])
        await verse.segment()
        verse.lookUp(verse.words[0])
        #expect(verse.highlight(of: session.selection) == 0..<1)
        #expect(session.block(for: [.verse(chapter.verses[1], in: chapter)]).highlight(of: session.selection) == nil)
        #expect(verse.highlight(of: nil) == nil)
    }

    @Test func blocksAreForgottenWhenTheReaderShowsAnotherChapter() async throws {
        let chapters = try chapters()
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        let text = LookupText.verse(chapters[0].verses[0], in: chapters[0])
        let block = session.block(for: [text])
        await block.segment()
        #expect(session.block(for: [text]) === block)
        session.showChapter(chapters[0].reference)
        #expect(session.block(for: [text]) === block)

        session.showChapter(chapters[1].reference)
        let again = session.block(for: [text])
        #expect(again !== block)
        // A block made again starts from the segmentation already found.
        #expect(again.pinyin.count == 2)
    }

    @Test func transcriptBlocksAreForgottenWhenTheirLineIsNoLongerShown() {
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        let lines = [line("神，爱龘人", id: "s0", isFinal: true), line("天地山", id: "s1", isFinal: true)]
        let texts = lines.map { LookupText.passage($0, session: id, sessionTitle: "") }
        let first = session.block(for: [texts[0]])
        let second = session.block(for: [texts[1]])
        session.shownTranscript = LookupTranscript(lines: TranscriptLines(lines.map(\.segment)), session: id, title: "")
        #expect(session.block(for: [texts[0]]) === first)

        session.shownTranscript = LookupTranscript(lines: TranscriptLines([lines[1].segment]), session: id, title: "")
        #expect(session.block(for: [texts[0]]) !== first)
        #expect(session.block(for: [texts[1]]) === second)

        session.shownTranscript = nil
        #expect(session.block(for: [texts[1]]) !== second)
    }
}
