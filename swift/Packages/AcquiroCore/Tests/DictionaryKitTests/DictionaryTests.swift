import Foundation
import Testing
@testable import DictionaryKit

private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private final class Fixture: Sendable {
    let directory: URL
    let url: URL
    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        url = directory.appendingPathComponent("dictionary.sqlite")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", root.appendingPathComponent("swift/scripts/build-dictionary.py").path, url.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw DictionaryError.invalidIndex }
    }
    deinit { try? FileManager.default.removeItem(at: directory) }
}
// Swift's once-only global initialization builds one real temporary index per test run.
private let fixture = Result { try Fixture() }
private func dictionary() throws -> ChineseDictionary {
    try ChineseDictionary(indexURL: fixture.get().url)
}

@Test func dartRealDataParity() async throws {
    // Captured by running DictionaryLoader.buildIndex in Dart against sorted bundled banks.
    let data = try Data(contentsOf: Bundle.module.url(forResource: "dart-ground-truth", withExtension: "json", subdirectory: "Fixtures")!)
    let expected = try JSONDecoder().decode([String: DictionaryEntry?].self, from: data)
    let dict = try dictionary()
    for (term, entry) in expected {
        #expect(try await dict.lookup(#require(ChineseWord(term))) == entry, "Dart parity: \(term)")
    }
    #expect(ChineseWord("") == nil)
    #expect(ChineseWord("你好，") == nil)
    #expect(try await dict.lookup(#require(ChineseWord("龘龘龘"))) == nil)
}

@Test func genesisTapSelection() async throws {
    let dict = try dictionary()
    let text = "起初，神创造天地。"
    let expected = ["起初", "起初", "起初", "神", "创造", "创造", "天地", "天地", "天地"]
    for (offset, term) in expected.enumerated() {
        #expect(try await dict.longestMatch(in: text, at: offset)?.entry.term == term)
    }
    #expect(try await dict.longestMatch(in: text, at: -1) == nil)
    #expect(try await dict.longestMatch(in: text, at: text.utf16.count) == nil)
    #expect(try await dict.longestMatch(in: "，", at: 0) == nil)
    #expect(try await dict.longestMatch(in: "🙂你好", at: 1) == nil)
    #expect(try await dict.longestMatch(in: "🙂你好", at: 3)?.entry.term == "你好")
    // A run of punctuation merges into the preceding token; every tap in it reports the same range.
    for offset in 0..<3 { #expect(try await dict.longestMatch(in: "神，，", at: offset)?.range == 0..<3) }
}

@Test func pinyinReferenceCases() throws {
    for (reading, tones) in [("xiāngbǎimù", [1,3,4]), ("yàbólán", [4,2,2]), ("nǐhao", [3,5]), ("nǚ’ér", [3,2]), ("shàngdì", [4,4]), ("ma1 ma2 ma3 ma4 ma5", [1,2,3,4,5]), ("de0", [5]), ("yuēdìng", [1,4])] {
        #expect(ChinesePinyin.syllables(for: reading, characterCount: tones.count)?.map(\.tone) == tones)
    }
    for (reading, parts) in [("bìnǚ", ["bì","nǚ"]), ("érnǚ", ["ér","nǚ"]), ("lǚè", ["lǚ","è"]), ("fāng’àn", ["fāng","àn"]), ("ni3 hao3", ["nǐ","hǎo"]), ("liu2 shui3 nv3", ["liú","shuǐ","nǚ"])] {
        #expect(ChinesePinyin.syllables(for: reading, characterCount: parts.count)?.map(\.text) == parts)
    }
    #expect(ChinesePinyin.syllables(for: "hello", characterCount: 2) == nil)
    #expect(ChinesePinyin.syllables(for: "nǐhǎo", characterCount: 1) == nil)
    let annotations = ChinesePinyin.annotations(in: "𠀀好，", reading: "hēhǎo", offset: 3)
    #expect(annotations.map(\.range) == [3..<5, 5..<6])
    #expect(annotations.map(\.syllable.text) == ["hē", "hǎo"])
}

@Test func measureHostLookup() async throws {
    _ = try fixture.get()
    let clock = ContinuousClock()
    let start = clock.now
    let dict = try dictionary()
    let opened = clock.now
    let query = try #require(ChineseWord("神"))
    let cold = clock.now
    _ = try await dict.lookup(query)
    let first = clock.now
    for _ in 0..<1000 { _ = try await dict.lookup(query) }
    // A long verse (Judges 6:1, 33 characters), segmented with its pinyin as the reader does.
    let verse = "以色列人又行耶和华眼中看为恶的事，耶和华就把他们交在米甸人手里七年。"
    let segmentStart = clock.now
    for _ in 0..<100 { _ = try await dict.segmented(verse) }
    print("SEGMENT BENCH 100 long verses=\(segmentStart.duration(to: clock.now))")
    print("DICTIONARY BENCH open=\(start.duration(to: opened)), first=\(cold.duration(to: first)), 1000 lookups=\(first.duration(to: clock.now))")
}

// Captured with a throwaway Flutter test running SegmentationService, mergeLookupSegments,
// the reader's word pattern, ChineseTones and the definition panel's labels on real data.
private struct DartLookup: Decodable {
    struct Token: Decodable {
        let start: Int, end: Int, wordStart: Int, wordEnd: Int
        let term: String?
        let syllables: [String]
        let tones: [Int]
    }
    struct Verse: Decodable { let text: String; let tokens: [Token] }
    struct Word: Decodable {
        struct Alternative: Decodable { let heading: String; let glosses: [String] }
        let reading: String, glosses: [String], alternatives: [Alternative], frequency: String
    }
    let verses: [String: Verse]
    let words: [String: Word]
    static func load() throws -> DartLookup {
        let url = try #require(Bundle.module.url(forResource: "dart-lookup", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(DartLookup.self, from: Data(contentsOf: url))
    }
}

@Test func verseSegmentationAndPinyinMatchDart() async throws {
    let dict = try dictionary()
    for (reference, verse) in try DartLookup.load().verses {
        let segmented = try await dict.segmented(verse.text)
        #expect(segmented.tokens.map(\.range) == verse.tokens.map { $0.start..<$0.end }, "\(reference) ranges")
        #expect(segmented.tokens.map(\.wordRange) == verse.tokens.map { $0.wordStart..<$0.wordEnd }, "\(reference) words")
        #expect(segmented.tokens.map(\.entry?.term) == verse.tokens.map(\.term), "\(reference) terms")
        // Every Han character of a known word carries its word's syllable, in order.
        #expect(segmented.pinyin.map(\.syllable.text) == verse.tokens.flatMap(\.syllables), "\(reference) pinyin")
        #expect(segmented.pinyin.map(\.syllable.tone) == verse.tokens.flatMap(\.tones), "\(reference) tones")
        let annotated = segmented.pinyin.map { segmented.substring($0.range) }
        #expect(annotated.allSatisfy { $0.unicodeScalars.count == 1 && isHan($0.unicodeScalars.first!) }, "\(reference) annotated characters")
    }
}

@Test func tapSelectsTheWordNotItsPunctuation() async throws {
    let segmented = try await dictionary().segmented("起初，神创造天地。")
    // The highlight and hit target is 起初 (0..<2); the comma only belongs to its token.
    #expect(segmented.tokens.first?.range == 0..<3)
    #expect(segmented.tokens.first.map { segmented.substring($0.wordRange) } == "起初")
    #expect(segmented.tokens.map { segmented.substring($0.wordRange) } == ["起初", "神", "创造", "天地"])
    let unknown = try await dictionary().segmented("「㐀」")
    #expect(unknown.tokens.map(\.entry) == [nil, nil])
    #expect(unknown.tokens.map(\.wordRange) == [0..<0, 1..<2])
    #expect(unknown.tokens.map(\.range) == [0..<1, 1..<3])
}

/// #97: CC-CEDICT has no 失丧, so longest matching (Flutter's too) split Matthew 10:39 as
/// 将要|失|丧生|命, offering "to die" for a hold on 丧. The override restores the CUV word.
@Test func matthew10v39KeepsShisangAndShengming() async throws {
    let dict = try dictionary()
    let text = "得着生命的，将要失丧生命；为我失丧生命的，将要得着生命。"
    let segmented = try await dict.segmented(text)
    #expect(segmented.text == text)
    #expect(segmented.tokens.map { segmented.substring($0.wordRange) } == [
        "得着", "生命", "的", "将要", "失丧", "生命", "为", "我", "失丧", "生命", "的", "将要", "得着", "生命",
    ])
    // Tap and hold resolve through the same token: every offset in 失丧 (8..<10, 15..<17) selects it.
    for offset in [8, 9, 15, 16] {
        let match = try #require(try await dict.longestMatch(in: text, at: offset))
        #expect(match.entry.term == "失丧")
        #expect(match.entry.primary.reading == "shīsàng")
    }
    #expect(try await dict.longestMatch(in: text, at: 10)?.range == 10..<13)
    #expect(try await dict.lookup(#require(ChineseWord("失喪")))?.primary.reading == "shīsàng")
    // The override adds a word; it does not shadow the characters' own entries.
    #expect(try await dict.lookup(#require(ChineseWord("丧生")))?.primary.glosses.first == "to die")
}

@Test func definitionMatchesTheFlutterPanel() async throws {
    let dict = try dictionary()
    for (term, expected) in try DartLookup.load().words {
        let word = try #require(ChineseWord(term))
        let entry = try #require(try await dict.lookup(word))
        let shown = WordDefinition(entry: entry, selectedText: term, inBible: true)
        #expect(shown.reading == expected.reading, "\(term)")
        #expect(shown.glosses == expected.glosses, "\(term)")
        #expect(shown.alternatives.map(\.heading) == expected.alternatives.map(\.heading), "\(term)")
        #expect(shown.alternatives.map(\.glosses) == expected.alternatives.map(\.glosses), "\(term)")
        #expect(shown.frequency == expected.frequency, "\(term)")
    }
    let scriptureWord = try #require(ChineseWord("圣经"))
    let scriptures = try #require(try await dict.lookup(scriptureWord))
    #expect(WordDefinition(entry: scriptures, selectedText: "圣经", inBible: false).glosses == scriptures.primary.glosses)
}
