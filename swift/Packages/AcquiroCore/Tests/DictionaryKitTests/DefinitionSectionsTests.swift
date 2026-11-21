import Testing
import DictionaryKit
import Foundation

/// Stand-ins for sections later slices add, so the rules run with more than Meaning.
private enum Section: Hashable, Sendable { case meaning, characters, ai }

/// Flutter's `_visibleSections`: Characters for every Chinese selection, after Meaning.
@Test func chineseOffersCharactersAfterMeaningSoThePickerShows() {
    let chinese = SectionState(available: DefinitionSection.available(isChinese: true, aiEnabled: false))
    #expect(chinese.available == [.meaning, .characters])
    #expect(chinese.active == .meaning)
    #expect(chinese.showsPicker)
    #expect(!SectionState(available: DefinitionSection.available(isChinese: false, aiEnabled: false)).showsPicker)
}

/// Flutter adds the Images and AI chips last, and only for the AI Powered switch; with it on,
/// even a selection with no Characters section gets the picker.
@Test func theAIPoweredSwitchAloneAddsImagesThenAIAsTheLastSections() {
    #expect(DefinitionSection.available(isChinese: true, aiEnabled: true) == [.meaning, .characters, .images, .ai])
    #expect(DefinitionSection.available(isChinese: false, aiEnabled: true) == [.meaning, .images, .ai])
    #expect(DefinitionSection.images.title == "Images")
    #expect(SectionState(available: DefinitionSection.available(isChinese: false, aiEnabled: true)).showsPicker)
    #expect(DefinitionSection.ai.title == "AI")
}

/// Turning AI off while AI is chosen shows Meaning, and AI comes back when it is on again.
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

/// Flutter's `openPanel` goes back to the dictionary each time the panel opens.
@Test func openingTheSheetReturnsToTheFirstSection() {
    var state = SectionState<Section>(available: [.meaning, .characters])
    state.select(.characters)
    state.opened(offering: [.meaning, .characters])
    #expect(state.active == .meaning)
}

/// Previous, next and another tap while open keep the reader's choice.
@Test func movingToAnotherWordKeepsTheChoice() {
    var state = SectionState<Section>(available: [.meaning, .characters, .ai])
    state.select(.ai)
    state.moved(offering: [.meaning, .characters, .ai])
    #expect(state.active == .ai)
}

/// A word that does not offer the chosen section shows the first one, and the choice
/// returns with the next word that offers it.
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

/// The line under each character of a longer word: reading and first meaning only.
@Test func aCharacterSummaryIsTheReadingAndFirstMeaning() throws {
    let holy = try entry(#"{"term":"圣","senses":[{"reading":"shèng","glosses":["holy","sacred"]},{"reading":"shēng","glosses":["x"]}],"frequencies":[]}"#)
    #expect(holy.characterSummary == "shèng · holy")
}

/// A component's alert lists the reading, every meaning, then other readings with theirs.
@Test func standaloneLinesListEveryReadingAndMeaning() throws {
    let hair = try entry(#"{"term":"发","senses":[{"reading":"fā","glosses":["to send","to emit"]},{"reading":"fà","glosses":["hair","Taiwan pr. [fa3]"]}],"frequencies":[]}"#)
    #expect(hair.standaloneLines == ["fā", "to send", "to emit", "fà: hair; Taiwan pr. [fa3]"])
}
