import AIKit
import BibleKit
import DictionaryKit
import Foundation
import LibraryKit
import ListenKit
import LookupKit
import Testing

private func entry(_ term: String) -> DictionaryEntry {
    try! JSONDecoder().decode(DictionaryEntry.self, from: Data(
        "{\"term\":\"\(term)\",\"senses\":[{\"reading\":\"jiao4 hui4\",\"glosses\":[\"church\"]}],\"frequencies\":[]}".utf8))
}

private let sessionID = UUID(uuidString: "6F1E2D3C-4B5A-4978-8695-A4B3C2D1E0F9")!

private let segment = TranscriptSegment(id: "s1", text: "我们今天讲福音。教会要彼此相爱。", startMs: 65_000, endMs: 70_000, isFinal: true)!

private func verse() throws -> Verse {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { ParsedVerse(book: $0, chapter: 1, number: 1, rawText: "神爱世人", text: "神爱世人") }
        }
    }
    return try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters.first?.verses.first)
}

@Suite struct WordSourceTests {
    @Test func transcriptWordCarriesOnlyItsPassageAsContext() throws {
        let passages = TranscriptChunks.split([segment])
        let second = try #require(passages.last)
        let word = WordSelection(.passage(second, session: sessionID, sessionTitle: "Sunday sermon"), range: 0..<2, entry: entry("教会"))

        #expect(word.text == "教会")
        #expect(word.context == "教会要彼此相爱。")
        #expect(word.source == .transcript(TranscriptPassageSource(session: sessionID, passageID: "s1/8", startMs: 65_000, sessionTitle: "Sunday sermon")))
        #expect(word.contextHeading == "TRANSCRIPT · 1:05")
        #expect(word.transcriptPassage?.label == "Sunday sermon · 1:05")
    }

    @Test func aWordSavedFromALineThatIsNowJoinedCountsAsSavedFromTheLineThatShowsIt() throws {
        let earlier = try #require(TranscriptSegment(id: "a", text: "他们把门关上了。", startMs: 0, endMs: 1_000, isFinal: true))
        let fragment = try #require(TranscriptSegment(id: "b", text: "教会。", startMs: 1_000, endMs: 2_000, isFinal: true))
        let church = try #require(WordSelection(.passage(fragment, session: sessionID, sessionTitle: "Sermon"),
                                                range: 0..<2, entry: entry("教会")).savedEntry)
        let fromFragment = WordSelection(.passage(fragment, session: sessionID, sessionTitle: "Sermon"), range: 0..<2, entry: entry("教会"))
        let saved = try #require(SavedWords().saving(church, from: fromFragment.savedContext)?.word(for: church))

        let joined = try #require(TranscriptChunks.lines([earlier, fragment]).first)
        #expect(joined.segment.text == "他们把门关上了。教会。")
        let word = WordSelection(.passage(joined, session: sessionID, sessionTitle: "Sermon"), range: 8..<10, entry: entry("教会"))
        #expect(word.text == "教会")
        #expect(word.isSaved(in: saved))
        #expect(word.savedContext.text == "他们把门关上了。教会。")

        let elsewhere = WordSelection(.passage(earlier, session: UUID(), sessionTitle: "Other"), range: 0..<2, entry: entry("教会"))
        #expect(!elsewhere.isSaved(in: saved))
    }

    @Test func transcriptWordOffersNoSaveVerseAndNoBibleSense() throws {
        let passage = try #require(TranscriptChunks.split([segment]).last)
        let word = WordSelection(.passage(passage, session: sessionID, sessionTitle: "Sunday sermon"), range: 0..<2, entry: entry("教会"))

        #expect(word.verse == nil)
        #expect(!word.inBible)
    }

    @Test func transcriptWordAsksAIAboutSpokenMandarinInItsPassage() throws {
        let passage = try #require(TranscriptChunks.split([segment]).last)
        let word = WordSelection(.passage(passage, session: sessionID, sessionTitle: "Sunday sermon"), range: 0..<2, entry: entry("教会"))
        let ai = AISelection(word)

        #expect(ai.isTranscript)
        #expect(ai.verseContext == "教会要彼此相爱。")
        #expect(ai.verseContextSelectionStart == 0)
        #expect(ai.selectedText == "教会")
        #expect(ai.glosses == ["church"])
    }

    @Test func readerWordKeepsItsVerseSaveAndBiblicalContext() throws {
        let verse = try verse()
        let reference = verse.reference
        let word = WordSelection(.verse(verse, in: nil), range: 1..<2, entry: entry("爱"))
        let ai = AISelection(word)

        #expect(word.source == .verse(reference))
        #expect(word.verse == reference)
        #expect(word.context == "神爱世人")
        #expect(word.inBible)
        #expect(word.contextHeading == "VERSE CONTEXT")
        #expect(!ai.isTranscript)
        #expect(ai.verseContext == "神爱世人")
        #expect(ai.verseContextSelectionStart == 1)
    }
}
