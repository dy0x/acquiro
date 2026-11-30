import BibleKit
@testable import DictionaryKit
import Foundation
import LibraryKit
import ListenKit
@testable import LookupKit
import Testing

/// 𠀀 sits outside the Basic Multilingual Plane, so it takes two UTF-16 units.
private let text = "神𠀀，爱"
private let sessionID = UUID(uuidString: "6F1E2D3C-4B5A-4978-8695-A4B3C2D1E0F9")!

/// One token per character. 爱 has no dictionary entry; the comma has an empty word range.
private func segments(_ text: String) -> SegmentedText {
    var offset = 0
    let tokens = text.unicodeScalars.map { scalar -> LookupToken in
        let range = offset..<(offset + scalar.utf16.count)
        offset = range.upperBound
        let entry: DictionaryEntry? = ["，", "爱"].contains(String(scalar)) ? nil : try! JSONDecoder().decode(DictionaryEntry.self, from: Data(
            "{\"term\":\"\(scalar)\",\"senses\":[{\"reading\":\"shen2\",\"glosses\":[\"god\"]}],\"frequencies\":[]}".utf8))
        return LookupToken(range: range, wordRange: String(scalar) == "，" ? range.lowerBound..<range.lowerBound : range, entry: entry)
    }
    return SegmentedText(text: text, tokens: tokens)
}

private func verse() throws -> Verse {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { ParsedVerse(book: $0, chapter: 1, number: 1, rawText: text, text: text) }
        }
    }
    return try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters.first?.verses.first)
}

private func passage() throws -> TranscriptSegment {
    try #require(TranscriptSegment(id: "s1", text: text, startMs: 65_000, endMs: 70_000, isFinal: true))
}

/// Both kinds of text: a verse, one at offset 10 in its paragraph, and a transcript passage.
private func texts() throws -> [LookupText] {
    [.verse(try verse(), in: nil), .verse(try verse(), in: nil, offset: 10),
     .passage(try passage(), session: sessionID, sessionTitle: "Sunday sermon")]
}

/// A point over the character at `index` in `context`, measured in the view's indices.
@MainActor private func at(_ index: Int, in text: LookupText, windowY: Double? = 100) -> LookupPoint {
    let viewIndex = index + text.offset
    return LookupPoint(window: windowY.map { (y: $0, height: 1000) }, characterIndex: { viewIndex },
                       wordIndex: { ranges in ranges.firstIndex { $0.contains(viewIndex) } })
}

@Suite @MainActor struct LookupTextTests {
    @Test(arguments: [0, 1, 2]) func wordsAfterACharacterOutsideTheBMPReadTheirOwnText(kind: Int) async throws {
        let text = try texts()[kind]
        let session = WordLookupSession(segment: { segments($0) })
        let segmented = try #require(await session.segmented(text))
        #expect(session.tap(text, at: at(1, in: text), segmented: segmented, dictionaryReady: true).isHandled)
        #expect(session.selection?.text == "𠀀")
        #expect(session.selection?.range == 1..<3)
        #expect(session.selection?.context == "神𠀀，爱")
        session.tap(text, at: at(4, in: text), segmented: segmented, dictionaryReady: true)
        #expect(session.selection?.text == "爱")
        #expect(session.selection?.range == 4..<5)
        #expect(session.selection?.source == text.source)
    }

    @Test(arguments: [0, 1, 2]) func tapBeforeSegmentationLooksUpTheWordOnceReady(kind: Int) async throws {
        let text = try texts()[kind]
        let session = WordLookupSession(segment: { segments($0) })
        guard case .lookingUp(let work) = session.tap(text, at: at(1, in: text), segmented: nil, dictionaryReady: true) else {
            Issue.record("Expected the tap to wait for segmentation"); return
        }
        await work.value
        #expect(session.selection?.text == "𠀀")
        #expect(session.selection?.entry != nil)
    }

    @Test(arguments: [0, 1, 2]) func dictionaryNotReadyOffersTheTappedHanCharacterAlone(kind: Int) throws {
        let text = try texts()[kind]
        let session = WordLookupSession(segment: { _ in nil })
        #expect(session.tap(text, at: at(1, in: text), segmented: nil, dictionaryReady: false).isHandled)
        #expect(session.selection?.text == "𠀀")
        #expect(session.selection?.range == 1..<3)
        #expect(session.selection?.entry == nil)
        #expect(session.isPresented)
    }

    @Test(arguments: [0, 1, 2]) func onlyHanCharactersAreLookedUpBeforeSegmentation(kind: Int) throws {
        let text = try texts()[kind]
        let session = WordLookupSession(segment: { _ in nil })
        #expect(!session.tap(text, at: at(3, in: text), segmented: nil, dictionaryReady: false).isHandled)
        #expect(session.selection == nil)
        #expect(!session.isPresented)
    }

    @Test func pointBeforeAParagraphVersesTextIsNotItsWord() throws {
        let text = LookupText.verse(try verse(), in: nil, offset: 10)
        let session = WordLookupSession(segment: { _ in nil })
        let before = LookupPoint(window: nil, characterIndex: { 9 }, wordIndex: { _ in nil })
        #expect(!session.tap(text, at: before, segmented: nil, dictionaryReady: false).isHandled)
        #expect(session.selection == nil)
    }

    @Test func missedTapClosesAnOpenSheetAndSaysSo() async throws {
        let text = try texts()[0]
        let session = WordLookupSession(segment: { segments($0) })
        let segmented = try #require(await session.segmented(text))
        session.tap(text, at: at(0, in: text), segmented: segmented, dictionaryReady: true)
        #expect(session.isPresented)
        let comma = session.tap(text, at: at(3, in: text), segmented: segmented, dictionaryReady: true)
        #expect(comma.isHandled)
        #expect(!session.isPresented)
        #expect(!session.tap(text, at: at(3, in: text), segmented: segmented, dictionaryReady: true).isHandled)
        #expect(session.tap(text, at: nil, segmented: segmented, dictionaryReady: true).isHandled == false)
    }

    @Test func suspendedLookupIgnoresTapsAndHolds() async throws {
        let text = try texts()[2]
        let session = WordLookupSession(segment: { segments($0) })
        let segmented = try #require(await session.segmented(text))
        session.suspended = true
        #expect(!session.tap(text, at: at(0, in: text), segmented: segmented, dictionaryReady: true).isHandled)
        #expect(session.heldWord(in: text, at: at(0, in: text), segmented: segmented) == nil)
        session.lookUp(token: 0, in: text, segmented: segmented)
        #expect(session.selection == nil)
    }

    @Test(arguments: [0, 1, 2]) func holdOffersOnlyKnownSegmentedWords(kind: Int) async throws {
        let text = try texts()[kind]
        let session = WordLookupSession(segment: { segments($0) })
        let segmented = try #require(await session.segmented(text))
        #expect(session.heldWord(in: text, at: at(1, in: text), segmented: segmented)?.text == "𠀀")
        #expect(session.heldWord(in: text, at: at(4, in: text), segmented: segmented) == nil)
        #expect(session.heldWord(in: text, at: at(1, in: text), segmented: nil) == nil)
        #expect(session.selection == nil)
    }

    @Test(arguments: [0, 1, 2]) func wordsInTheLowerHalfOfTheWindowAreRevealed(kind: Int) async throws {
        let text = try texts()[kind]
        let session = WordLookupSession(segment: { segments($0) })
        let segmented = try #require(await session.segmented(text))
        session.tap(text, at: at(0, in: text, windowY: 500), segmented: segmented, dictionaryReady: true)
        #expect(session.reveal == nil)
        session.tap(text, at: at(0, in: text, windowY: nil), segmented: segmented, dictionaryReady: true)
        #expect(session.reveal == nil)
        session.tap(text, at: at(0, in: text, windowY: 501), segmented: segmented, dictionaryReady: true)
        let first = try #require(session.reveal)
        #expect(first.source == text.source)
        session.tap(text, at: at(0, in: text, windowY: 900), segmented: nil, dictionaryReady: false)
        #expect(session.reveal?.source == text.source)
        #expect(session.reveal != first)
    }

    @Test func verseWordSavesWithItsVerseAndPassageWordWithItsSessionAndTime() async throws {
        let verse = try verse()
        let inVerse = WordSelection(.verse(verse, in: nil), range: 0..<1, entry: segments(text).tokens[0].entry)
        let inPassage = WordSelection(.passage(try passage(), session: sessionID, sessionTitle: "Sunday sermon"), range: 0..<1,
                                      entry: segments(text).tokens[0].entry)

        #expect(inVerse.savedContext == SavedWordContext(reference: LibraryReference(verse.reference), text: text))
        #expect(inPassage.savedContext == SavedWordContext(transcriptSession: sessionID, passageID: "s1",
                                                           label: "Sunday sermon · 1:05", text: text))
        #expect(inVerse.savedEntry == SavedWordEntry(word: "神", pinyin: "shen2", definition: ["god"]))
        #expect(inPassage.savedEntry == inVerse.savedEntry)
        #expect(WordSelection(.verse(verse, in: nil), range: 0..<1, entry: nil).savedEntry == nil)
    }
}
