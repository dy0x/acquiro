import BibleKit
@testable import DictionaryKit
import Foundation
import ListenKit
@testable import LookupKit
import Testing

/// Which host shows the definition, and what happens when it leaves the screen or its sheet closes.
@Suite @MainActor struct WordLookupPresentationTests {
    private let verse: Verse
    private let line = TranscriptSegment(id: "s1", text: "天地", startMs: 0, endMs: 1000, isFinal: true)!

    init() throws {
        struct Parser: BibleParser {
            func parse(_ data: Data) throws -> [ParsedVerse] {
                BookID.allCases.map { ParsedVerse(book: $0, chapter: 1, number: 1, rawText: "天地", text: "天地") }
            }
        }
        verse = try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters.first?.verses.first)
    }

    private func session(showing host: WordLookupHost?) -> WordLookupSession {
        let session = WordLookupSession(segment: { fixtureSegments($0) })
        session.visibleHost = host
        return session
    }

    private func selectVerseWord(in session: WordLookupSession) {
        session.lookUp(token: 0, in: .verse(verse, in: nil), segmented: fixtureSegments(verse.text))
    }

    private func selectLineWord(in session: WordLookupSession) {
        session.lookUp(token: 0, in: .passage(line, session: UUID(), sessionTitle: ""), segmented: fixtureSegments(line.text))
    }

    @Test func onlyTheSelectionsHostPresents() {
        let session = session(showing: .transcript)
        selectLineWord(in: session)
        #expect(session.isPresented(in: .transcript))
        #expect(!session.isPresented(in: .reader))
    }

    /// Listen to Bible with a transcript word open: the word closes, and the hidden Listen sheet
    /// reporting its close afterwards cannot clear a verse word chosen since.
    @Test func leavingTheHostClosesItsWordAndItsLateCloseKeepsTheNextWord() {
        let session = session(showing: .transcript)
        selectLineWord(in: session)
        session.visibleHost = .reader
        #expect(!session.isPresented)
        #expect(session.selection == nil)

        selectVerseWord(in: session)
        session.sheetClosed(by: .transcript)
        #expect(session.selection?.verse == verse.reference)
        #expect(session.isPresented(in: .reader))
    }

    @Test(arguments: [WordLookupHost?.none, .transcript])
    func leavingTheReaderClosesItsWord(for next: WordLookupHost?) {
        let session = session(showing: .reader)
        selectVerseWord(in: session)
        session.visibleHost = next
        #expect(session.selection == nil)
        #expect(!session.isPresented)
    }

    @Test func navigationThatKeepsTheHostKeepsTheWord() {
        let session = session(showing: .reader)
        selectVerseWord(in: session)
        session.visibleHost = .reader
        #expect(session.isPresented(in: .reader))
    }

    @Test func closingTheHostsSheetClearsTheWord() {
        let session = session(showing: .reader)
        selectVerseWord(in: session)
        session.dismiss()
        #expect(session.selection != nil)
        session.sheetClosed(by: .reader)
        #expect(session.selection == nil)
    }

    @Test func dismissThenWaitsForTheVisibleHostsSheetToClose() {
        let session = session(showing: .reader)
        selectVerseWord(in: session)
        var ran = 0
        session.dismiss { ran += 1 }
        #expect(!session.isPresented)
        #expect(ran == 0)
        session.sheetClosed(by: .transcript)
        #expect(ran == 0)
        session.sheetClosed(by: .reader)
        #expect(ran == 1)
        session.sheetClosed(by: .reader)
        #expect(ran == 1)
    }

    /// A study tab request or Open AI settings must run even when no visible sheet will report closing.
    @Test func dismissThenRunsAtOnceWhenNoVisibleHostIsPresenting() {
        let nothing = session(showing: .reader)
        var ran = 0
        nothing.dismiss { ran += 1 }
        #expect(ran == 1)

        let hidden = session(showing: .reader)
        selectLineWord(in: hidden)
        hidden.dismiss { ran += 1 }
        #expect(ran == 2)

        let away = session(showing: nil)
        selectVerseWord(in: away)
        away.dismiss { ran += 1 }
        #expect(ran == 3)
    }

    @Test func dismissThenRunsWhenTheHostLeavesBeforeItsSheetCloses() {
        let session = session(showing: .reader)
        selectVerseWord(in: session)
        var ran = 0
        session.dismiss { ran += 1 }
        session.visibleHost = nil
        #expect(ran == 1)
        session.sheetClosed(by: .reader)
        #expect(ran == 1)
    }

    /// Rotation or a Split View resize hands the open word between the bottom sheet and the side
    /// panel. The presenter that stops showing it reports closing, but the word is still open.
    @Test func aCloseReportedWhileTheWordIsStillOpenKeepsIt() {
        let session = session(showing: .reader)
        selectVerseWord(in: session)
        var ran = 0
        session.sheetClosed(by: .reader)
        #expect(session.isPresented(in: .reader))
        #expect(session.selection?.verse == verse.reference)

        session.dismiss { ran += 1 }
        session.sheetClosed(by: .reader)
        #expect(session.selection == nil)
        #expect(ran == 1)
    }

    /// At regular width the live transcript can show beside the reader. Its words open in the
    /// reader's definition, so the hidden Listen tab never presents them.
    @Test func aTranscriptBesideTheReaderOpensItsWordsInTheReader() {
        let session = session(showing: .reader)
        session.transcriptBesideReader = true
        selectLineWord(in: session)
        #expect(session.isPresented(in: .reader))
        #expect(!session.isPresented(in: .transcript))
        #expect(session.transcriptWordPresented)

        selectVerseWord(in: session)
        #expect(session.isPresented(in: .reader))
        #expect(!session.transcriptWordPresented)
    }

    /// Hiding the column, or the column giving way to the panel, closes a transcript word open
    /// beside the reader, since nothing shows its line any more. A verse word stays open.
    @Test func hidingTheTranscriptBesideTheReaderClosesOnlyItsWord() {
        let session = session(showing: .reader)
        session.transcriptBesideReader = true
        selectLineWord(in: session)
        session.transcriptBesideReader = false
        #expect(session.selection == nil)

        session.transcriptBesideReader = true
        selectVerseWord(in: session)
        session.transcriptBesideReader = false
        #expect(session.isPresented(in: .reader))
    }
}
