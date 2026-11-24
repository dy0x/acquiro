import Testing
import DictionaryKit
import Foundation

private enum Section: Hashable, Sendable { case meaning, characters, ai }

@Test func chineseOffersCharactersAfterMeaningSoThePickerShows() {
    let chinese = SectionState(available: DefinitionSection.available(isChinese: true, aiEnabled: false))
    #expect(chinese.available == [.meaning, .characters])
    #expect(chinese.active == .meaning)
    #expect(chinese.showsPicker)
    #expect(!SectionState(available: DefinitionSection.available(isChinese: false, aiEnabled: false)).showsPicker)
}

@Test func theAIPoweredSwitchAloneAddsImagesThenAIAsTheLastSections() {
    #expect(DefinitionSection.available(isChinese: true, aiEnabled: true) == [.meaning, .characters, .images, .ai])
    #expect(DefinitionSection.available(isChinese: false, aiEnabled: true) == [.meaning, .images, .ai])
    #expect(DefinitionSection.images.title == "Images")
    #expect(SectionState(available: DefinitionSection.available(isChinese: false, aiEnabled: true)).showsPicker)
    #expect(DefinitionSection.ai.title == "AI")
}

@Test func switchingAIOffFallsBackToMeaning() {
    var state = SectionState(available: DefinitionSection.available(isChinese: true, aiEnabled: true))
    state.select(.ai)
    state.moved(offering: DefinitionSection.available(isChinese: true, aiEnabled: false))
    #expect(state.active == .meaning)
    state.moved(offering: DefinitionSection.available(isChinese: true, aiEnabled: true))
    #expect(state.active == .ai)
}

@Test func thePickerShowsOnlyWithTwoOrMoreSections() {
    #expect(!SectionState<Section>(available: [.meaning]).showsPicker)
    #expect(SectionState<Section>(available: [.meaning, .characters]).showsPicker)
}

@Test func openingTheSheetReturnsToTheFirstSection() {
    var state = SectionState<Section>(available: [.meaning, .characters])
    state.select(.characters)
    state.opened(offering: [.meaning, .characters])
    #expect(state.active == .meaning)
}

@Test func movingToAnotherWordKeepsTheChoice() {
    var state = SectionState<Section>(available: [.meaning, .characters, .ai])
    state.select(.ai)
    state.moved(offering: [.meaning, .characters, .ai])
    #expect(state.active == .ai)
}

@Test func anUnofferedChoiceFallsBackWithoutBeingForgotten() {
    var state = SectionState<Section>(available: [.meaning, .characters])
    state.select(.characters)
    state.moved(offering: [.meaning])
    #expect(state.active == .meaning)
    #expect(!state.showsPicker)
    state.moved(offering: [.meaning, .characters])
    #expect(state.active == .characters)
}

@Test func selectingASectionTheWordLacksIsIgnored() {
    var state = SectionState<Section>(available: [.meaning, .characters])
    state.select(.ai)
    #expect(state.active == .meaning)
}

private func entry(_ json: String) throws -> DictionaryEntry {
    try JSONDecoder().decode(DictionaryEntry.self, from: Data(json.utf8))
}

@Test func aCharacterSummaryIsTheReadingAndFirstMeaning() throws {
    let holy = try entry(#"{"term":"圣","senses":[{"reading":"shèng","glosses":["holy","sacred"]},{"reading":"shēng","glosses":["x"]}],"frequencies":[]}"#)
    #expect(holy.characterSummary == "shèng · holy")
}

@Test func standaloneLinesListEveryReadingAndMeaning() throws {
    let hair = try entry(#"{"term":"发","senses":[{"reading":"fā","glosses":["to send","to emit"]},{"reading":"fà","glosses":["hair","Taiwan pr. [fa3]"]}],"frequencies":[]}"#)
    #expect(hair.standaloneLines == ["fā", "to send", "to emit", "fà: hair; Taiwan pr. [fa3]"])
}
