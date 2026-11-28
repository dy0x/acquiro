import ComponentsKit
import Foundation
import Testing

private let dictionaryURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("assets/data/character_components/dictionary.txt")
private let components = try! CharacterComponents(contentsOf: dictionaryURL)

@Test func aSelectionWithNoHanSaysSoWhateverTheFileState() {
    for state in [ComponentsLoadState.loading, .failed, .loaded(components)] {
        guard case .noSelection = CharactersContent(selection: "，A1", components: state) else {
            Issue.record("expected noSelection"); return
        }
    }
    #expect(!CharactersContent.needsComponents(selection: "，A1"))
    #expect(CharactersContent.needsComponents(selection: "神，"))
}

@Test func aWordWithHanShowsTheFileStateUntilItLoads() {
    guard case .loading = CharactersContent(selection: "神", components: .loading) else { Issue.record("loading"); return }
    guard case .failed = CharactersContent(selection: "神", components: .failed) else { Issue.record("failed"); return }
}

@Test func breakdownsFollowTheSelectionsHanCharacters() throws {
    guard case .breakdowns(let one, let oneSummaries) = CharactersContent(selection: "神", components: .loaded(components)) else {
        Issue.record("one character"); return
    }
    #expect(one.map(\.character.text) == ["神"])
    #expect(!oneSummaries)

    guard case .breakdowns(let several, let severalSummaries) = CharactersContent(selection: "神A，𠀀神", components: .loaded(components)) else {
        Issue.record("several characters"); return
    }
    #expect(several.map(\.character.text) == ["神", "𠀀", "神"])
    #expect(several[1].content == .unavailable)
    #expect(severalSummaries)
}

@Test func aSingleHanCharacterWithPunctuationHasNoReadingLine() {
    guard case .breakdowns(_, let summaries) = CharactersContent(selection: "神。", components: .loaded(components)) else {
        Issue.record("breakdowns"); return
    }
    #expect(!summaries)
}

private func breakdowns(_ selection: String) -> [CharacterBreakdown] {
    guard case .breakdowns(let breakdowns, _) = CharactersContent(selection: selection, components: .loaded(components)) else {
        Issue.record("no breakdowns for \(selection)"); return []
    }
    return breakdowns
}

private func rows(_ breakdown: CharacterBreakdown) -> [String] {
    guard case .components(let parts) = breakdown.content else { return [] }
    return parts.map { "\($0.part.text) \($0.gloss?.reading ?? "-") \($0.gloss?.meaning ?? "-")\($0.isRadical ? " radical" : "")" }
}

@Test func eachPartAndTheRadicalCarryTheirReadingAndMeaning() throws {
    let 想 = try #require(breakdowns("想").first)
    #expect(想.radical == .init(scalar: "心", gloss: .init(reading: "xīn", meaning: "heart; mind; soul")))
    #expect(rows(想) == ["相 xiāng mutual, reciprocal; equal; each other", "心 xīn heart; mind; soul radical"])
    #expect(想.notes.isEmpty)
}

@Test func aRadicalOutsideThePartsGetsItsOwnRowAndAPartWithNoDataSaysSo() throws {
    let 光 = try #require(breakdowns("光").first)
    #expect(光.radical == .init(scalar: "儿", gloss: .init(reading: "ér", meaning: "son, child")))
    #expect(rows(光) == ["⺌ - -", "兀 wù weak; lame"])
    #expect(光.notes.isEmpty)
    #expect(ComponentsText.noGloss == "No reading or meaning in the dictionary's data.")
}

@Test func anUnknownPartStillSaysItIsNotInTheData() throws {
    let 水 = try #require(breakdowns("水").first)
    #expect(rows(水) == ["亅 jué hook", "？ - -"])
    #expect(水.radical?.gloss?.meaning == "water, liquid, lotion, juice")
    #expect(水.notes == [.someComponentsUnknown])
    #expect(ComponentsText.unknownPart == "Not in the dictionary's data.")
}

@Test func aSingleComponentCharacterListsThatPartAsTheRadical() throws {
    let 由 = try #require(breakdowns("由").first)
    #expect(由.radical?.scalar == "田")
    #expect(rows(由) == ["田 tián field, farm, arable land; cultivated radical"])
}

@Test func aCharacterWithoutPartsKeepsItsRadicalRowAndMessage() throws {
    let 人 = try #require(breakdowns("人").first)
    #expect(人.content == .unavailable)
    #expect(人.radical == .init(scalar: "人", gloss: .init(reading: "rén", meaning: "man, person; people")))
    let absent = try #require(breakdowns("𠀀").first)
    #expect(absent.radical == nil)
}

@Test func aMultiCharacterWordGivesEachCharacterItsOwnRows() {
    let word = breakdowns("神光")
    #expect(word.map(\.character.text) == ["神", "光"])
    #expect(word.map { $0.radical?.scalar } == ["礻", "儿"])
    #expect(rows(word[0]) == ["礻 shì spirit radical", "申 shēn to report; to extend; to explain; to declare"])
}

@Test func severalReadingsAreJoinedAndAMissingMeaningIsLeftOut() throws {
    let source = Data(#"{"character":"乐","radical":"丿","decomposition":"？","pinyin":["lè","yuè"],"definition":"happy; music"}"#.utf8)
    let index = try CharacterComponents(parsing: source)
    #expect(index.gloss(of: "乐") == .init(reading: "lè, yuè", meaning: "happy; music"))
    let bare = try CharacterComponents(parsing: Data(#"{"character":"⺌","radical":"⺌","decomposition":"？","pinyin":[],"definition":null}"#.utf8))
    #expect(bare.gloss(of: "⺌") == nil)
    let readingOnly = try CharacterComponents(parsing: Data(#"{"character":"⺼","radical":"⺼","decomposition":"？","pinyin":[],"definition":"meat"}"#.utf8))
    #expect(readingOnly.gloss(of: "⺼") == .init(reading: nil, meaning: "meat"))
}
