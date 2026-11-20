import ComponentsKit
import Foundation
import Testing

private let dictionaryURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("assets/data/character_components/dictionary.txt")
private let components = try! CharacterComponents(contentsOf: dictionaryURL)

/// Flutter checks for Han before it watches the components provider, so a selection with
/// none says so even while the file is loading or after it failed, and never loads it.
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

/// One character: its breakdown, no reading line. Several: one breakdown each, in order
/// with repeats, and a reading line under each. Punctuation and Latin are dropped.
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

/// The punctuation around a single character does not make it a multi-character word.
@Test func aSingleHanCharacterWithPunctuationHasNoReadingLine() {
    guard case .breakdowns(_, let summaries) = CharactersContent(selection: "神。", components: .loaded(components)) else {
        Issue.record("breakdowns"); return
    }
    #expect(!summaries)
}

/// Flutter's order of checks: loading, then failed, then no entry, then the entry.
@Test func theComponentAlertLeadsWithTheCautionThenTheDictionaryState() {
    let caution = "Standalone dictionary entry. Its meaning may not explain its role in this character.\n\n"
    #expect(ComponentEntry.dictionaryLoading.alertMessage == caution + "Dictionary is loading. Please try again.")
    #expect(ComponentEntry.dictionaryFailed.alertMessage == caution + "Dictionary could not be loaded.")
    #expect(ComponentEntry.noEntry.alertMessage == caution + "No dictionary entry available for this component.")
    #expect(ComponentEntry.entry(lines: ["shēn", "to stretch"]).alertMessage == caution + "shēn\nto stretch")
}

@Test func aSubstituteGlyphKeepsTheRadicalMarkAndNoteWording() throws {
    let breakdown = components.breakdown(of: HanCharacter("神".unicodeScalars.first!)!)
    guard case .components(let chips) = breakdown.content else { Issue.record("chips"); return }
    let radical = try #require(chips.first { $0.isRadical })
    #expect(radical.label(showing: "U+793B") == "U+793B · radical")
    let note = CharacterBreakdown.Note.dictionaryRadical("⺮".unicodeScalars.first!)
    #expect(note.text(showingRadical: { _ in "U+2EAE" }) == "Dictionary radical: U+2EAE")
    #expect(CharacterBreakdown.Note.noSmallerParts.text(showingRadical: { _ in "x" }) == "No smaller parts supplied by the source.")
}
