import Foundation
import Testing
import SettingsKit
import LibraryKit

private let john316 = SavedWordContext(reference: LibraryReference(bookAbbr: "John", chapter: 3, verse: 16),
                                       text: "神爱世人，甚至将他的独生子赐给他们")
private let rom323 = SavedWordContext(reference: LibraryReference(bookAbbr: "Rom", chapter: 3, verse: 23),
                                      text: "因为世人都犯了罪，亏缺了神的荣耀")
private let header = "#separator:comma\n#html:true\n#columns:Word,Back,Pinyin,Meaning,Passage,Reference,Key\n#guid column:7\n#if matches:update current\n"

@MainActor private func saved(_ saves: [(SavedWordEntry, SavedWordContext)]) throws -> [SavedWord] {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    var words = SavedWords()
    for (entry, context) in saves { words = try editor.save(entry, from: context) }
    return words.words
}

@MainActor @Test func eachEntryIsOneCardBuiltFromItsFirstContext() throws {
    let world = SavedWordEntry(word: "世人", pinyin: "shì rén", definition: ["people of the world", "mankind"])
    let love = SavedWordEntry(word: "爱", pinyin: "ài", definition: ["to love"])
    let words = try saved([(world, john316), (love, john316), (world, rom323)])
    let csv = try #require(AnkiExport.csv(words))
    #expect(csv == header
        + "\"世人\",\"shì rén<br>people of the world; mankind<br>神爱世人，甚至将他的独生子赐给他们<br>约翰福音 3:16\","
        + "\"shì rén\",\"people of the world; mankind\",\"神爱世人，甚至将他的独生子赐给他们\",\"约翰福音 3:16\",\"世人|shì rén\"\n"
        + "\"爱\",\"ài<br>to love<br>神爱世人，甚至将他的独生子赐给他们<br>约翰福音 3:16\","
        + "\"ài\",\"to love\",\"神爱世人，甚至将他的独生子赐给他们\",\"约翰福音 3:16\",\"爱|ài\"\n")
}

@MainActor @Test func aTranscriptPassageShowsItsLabel() throws {
    let passage = SavedWordContext(transcriptSession: UUID(), passageID: "p1",
                                   label: "Listening · 23 Nov 2026 at 10:02 · 1:05", text: "我们今天读约翰福音")
    let words = try saved([(SavedWordEntry(word: "今天", pinyin: "jīn tiān", definition: ["today"]), passage)])
    let csv = try #require(AnkiExport.csv(words))
    #expect(csv.hasSuffix("\"今天\",\"jīn tiān<br>today<br>我们今天读约翰福音<br>Listening · 23 Nov 2026 at 10:02 · 1:05\","
        + "\"jīn tiān\",\"today\",\"我们今天读约翰福音\",\"Listening · 23 Nov 2026 at 10:02 · 1:05\",\"今天|jīn tiān\"\n"))
}

@MainActor @Test func chineseAndToneMarkedPinyinSurviveAsUTF8() throws {
    let entry = SavedWordEntry(word: "独生子", pinyin: "dú shēng zǐ", definition: ["only son"])
    let csv = try #require(AnkiExport.csv(try saved([(entry, john316)])))
    let decoded = try #require(String(data: Data(csv.utf8), encoding: .utf8))
    #expect(decoded.contains("\n\"独生子\",\"dú shēng zǐ<br>only son<br>"))
    #expect(decoded.hasSuffix(",\"独生子|dú shēng zǐ\"\n"))
    #expect(decoded.unicodeScalars.contains("\u{01D0}"), "ǐ stays one precomposed scalar")
}

@MainActor @Test func quotesCommasLineBreaksAndMarkupAreEscaped() throws {
    let entry = SavedWordEntry(word: "说", pinyin: "shuō",
                               definition: ["to say \"hello\", or speak", "line one\nline two", "A & B <i>"])
    let csv = try #require(AnkiExport.csv(try saved([(entry, john316)])))
    #expect(csv == header
        + "\"说\",\"shuō<br>to say \"\"hello\"\", or speak; line one\nline two; A &amp; B &lt;i&gt;<br>"
        + "神爱世人，甚至将他的独生子赐给他们<br>约翰福音 3:16\","
        + "\"shuō\",\"to say \"\"hello\"\", or speak; line one\nline two; A &amp; B &lt;i&gt;\","
        + "\"神爱世人，甚至将他的独生子赐给他们\",\"约翰福音 3:16\",\"说|shuō\"\n")
}

@MainActor @Test func missingPinyinAndMeaningsAreLeftOutOfTheBack() throws {
    let entry = SavedWordEntry(word: "啊", pinyin: "", definition: [])
    let csv = try #require(AnkiExport.csv(try saved([(entry, john316)])))
    #expect(csv.hasSuffix("\"啊\",\"神爱世人，甚至将他的独生子赐给他们<br>约翰福音 3:16\",\"\",\"\","
        + "\"神爱世人，甚至将他的独生子赐给他们\",\"约翰福音 3:16\",\"啊|\"\n"))
}

@Test func anEmptyCollectionHasNoExport() {
    #expect(AnkiExport.csv([]) == nil)
}
