import Testing
import DictionaryKit

/// Stand-ins for sections later slices add, so the rules run with more than Meaning.
private enum Section: Hashable, Sendable { case meaning, characters, ai }

@Test func meaningIsTheOnlySectionSoNoPickerShows() {
    let state = SectionState(available: DefinitionSection.available)
    #expect(state.active == .meaning)
    #expect(!state.showsPicker)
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
