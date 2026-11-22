import AIKit
import BibleKit
import DictionaryKit
import Foundation
import ImageSearchKit
import ListenKit
import LookupKit
import Synchronization
import Testing

// #96: CC-CEDICT's first sense for 井 is the Jing constellation and for 狮子 the star sign
// Leo, so the Images section planned and fell back on the namesake instead of a well and a lion.

/// The bundled index's entries, as `swift/scripts/build-dictionary.py` writes them.
private func entry(_ json: String) -> DictionaryEntry {
    try! JSONDecoder().decode(DictionaryEntry.self, from: Data(json.utf8))
}

private let jing = entry(#"{"term":"井","senses":[{"reading":"jǐng","glosses":["Jing, one of the 28 constellations of Chinese astronomy","surname Jing"]},{"reading":"jǐng","glosses":["a well","CL:口[kǒu]","neat","orderly"]}],"frequencies":[]}"#)
private let shizi = entry(#"{"term":"狮子","senses":[{"reading":"shīzǐ","glosses":["Leo (star sign)","Shihtzu township in Pingtung County 屏東縣|屏东县[píngdōngxiàn], Taiwan"]},{"reading":"shīzi","glosses":["lion","CL:隻|只[zhī],頭|头[tóu]"]}],"frequencies":[]}"#)
private let shizizuo = entry(#"{"term":"狮子座","senses":[{"reading":"shīzizuò","glosses":["Leo (constellation and sign of the zodiac)"]}],"frequencies":[]}"#)

private let genesis29v2 = "看见田间有一口井，有三群羊卧在井旁；因为人饮羊群都是用那井里的水。井口上的石头是大的。"
private let daniel6v22 = "我的神差遣使者，封住狮子的口，叫狮子不伤我；因我在神面前无辜，我在王面前也没有行过亏损的事。"

private func verse() throws -> VerseReference {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { ParsedVerse(book: $0, chapter: 1, number: 1, rawText: "神", text: "神") }
        }
    }
    return try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters.first?.verses.first).reference
}

private func word(_ text: String, in context: String, entry: DictionaryEntry) throws -> WordSelection {
    let start = try #require(context.range(of: text)).lowerBound.utf16Offset(in: context)
    return WordSelection(verse: try verse(), verseText: context, range: start..<(start + text.utf16.count), text: text, entry: entry)
}

/// A spoken passage, for the astronomical contexts the Bible does not have.
private func spoken(_ text: String, in context: String, entry: DictionaryEntry) throws -> WordSelection {
    let segment = try #require(TranscriptSegment(id: "s", text: context, startMs: 0, endMs: 1_000, isFinal: true))
    let passage = try #require(TranscriptChunks.split(segment).first)
    let start = try #require(context.range(of: text)).lowerBound.utf16Offset(in: context)
    return WordSelection(passage: passage, session: UUID(), range: start..<(start + text.utf16.count), entry: entry)
}

private final class ReplayGenerator: AIOnDeviceGenerating, Sendable {
    private let answers: Mutex<[Result<String?, AppleOnDeviceError>]>
    let prompts = Mutex<[String]>([])
    init(_ answers: [Result<String?, AppleOnDeviceError>]) { self.answers = Mutex(answers) }
    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String { fatalError("free text is not used") }
    func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        prompts.withLock { $0.append(prompt) }
        let next = answers.withLock { $0.isEmpty ? .success(nil) : $0.removeFirst() }
        return String(decoding: try JSONSerialization.data(withJSONObject: ["query": try next.get() as Any? ?? NSNull()]), as: UTF8.self)
    }
}

private func images(_ word: WordSelection, _ answers: [Result<String?, AppleOnDeviceError>]) async throws
    -> (searched: [ImageSearchQuery], prompts: [String]) {
    let searched = Mutex<[ImageSearchQuery]>([])
    let generator = ReplayGenerator(answers)
    let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: generator), search: { query in
        searched.withLock { $0.append(query) }
        return []
    })
    _ = try await lookup.run(AISelection(imagesOf: word))
    return (searched.withLock { $0 }, generator.prompts.withLock { $0 })
}

@Test func ordinaryMeaningsLeadTheImageSearchAndNamesakesStay() throws {
    let well = AISelection(imagesOf: try word("井", in: genesis29v2, entry: jing))
    #expect(well.glosses == ["a well", "Jing, one of the 28 constellations of Chinese astronomy", "CL:口[kǒu]", "neat", "orderly", "surname Jing"])
    let lion = AISelection(imagesOf: try word("狮子", in: daniel6v22, entry: shizi))
    #expect(lion.glosses.prefix(2) == ["lion", "Leo (star sign)"])
    #expect(lion.glosses.count == 4)
    // A word that is only the constellation keeps it.
    let leo = AISelection(imagesOf: try spoken("狮子座", in: "我是狮子座的。", entry: shizizuo))
    #expect(leo.glosses == ["Leo (constellation and sign of the zodiac)"])
    // The definition sheet's order, which the AI tools are sent, is unchanged.
    #expect(AISelection(try word("井", in: genesis29v2, entry: jing)).glosses.first == "Jing, one of the 28 constellations of Chinese astronomy")
}

@Test func aWellAndALionInTheirVersesAreSearched() async throws {
    let well = try await images(try word("井", in: genesis29v2, entry: jing), [.success("stone well")])
    #expect(well.searched == [ImageSearchQuery("stone well", kind: .planned)])
    #expect(well.prompts.first?.contains(#""dictionary":["a well","Jing, one of the 28 constellations of Chinese astronomy"#) == true)
    // Before #96 "lion" named nothing in "Leo (star sign)" and was rejected as ungrounded.
    let lion = try await images(try word("狮子", in: daniel6v22, entry: shizi), [.success("lion")])
    #expect(lion.searched == [ImageSearchQuery("lion", kind: .planned)])
}

@Test func whenPlanningFailsTheDictionarySearchesTheOrdinaryMeaning() async throws {
    let well = try await images(try word("井", in: genesis29v2, entry: jing), [.failure(.generation)])
    #expect(well.searched == [ImageSearchQuery("well", kind: .dictionary)])
    let lion = try await images(try word("狮子", in: daniel6v22, entry: shizi), [.failure(.generation)])
    #expect(lion.searched == [ImageSearchQuery("lion", kind: .dictionary)])
}

@Test func anAstronomicalPassageCanStillChooseTheConstellation() async throws {
    let leo = try await images(try spoken("狮子", in: "今晚可以看见狮子星座。", entry: shizi), [.success("Leo constellation")])
    #expect(leo.searched == [ImageSearchQuery("Leo constellation", kind: .planned)])
    let jingStar = try await images(try spoken("井", in: "二十八宿里有井宿。", entry: jing), [.success("Jing constellation")])
    #expect(jingStar.searched == [ImageSearchQuery("Jing constellation", kind: .planned)])
}
