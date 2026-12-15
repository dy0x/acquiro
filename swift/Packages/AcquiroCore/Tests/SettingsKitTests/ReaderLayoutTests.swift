import Testing
@testable import SettingsKit

private func layout(_ width: WidthClass, _ windowWidth: Double, _ mode: ReadingMode = .verse,
                    showEnglish: Bool = false, textSize: Double = 20, fontScale: Double = 1) -> ReaderLayout {
    ReaderLayout(width: width, windowWidth: windowWidth, mode: mode, showEnglish: showEnglish,
                 textSize: TextSize(textSize), fontScale: fontScale)
}

/// The iPhone guard: compact width is today's reader in every combination.
@Test(arguments: [ReadingMode.verse, .paragraph], [false, true])
func compactWidthIsTodaysLayout(mode: ReadingMode, showEnglish: Bool) {
    for windowWidth in [320.0, 393, 440, 1024] {
        let result = layout(.compact, windowWidth, mode, showEnglish: showEnglish)
        #expect(result.verses == .stacked)
        #expect(result.columnCap == nil)
        #expect(result.definition == .bottomSheet)
    }
}

/// Regular width without side-by-side verses: one centred column, capped, with the
/// definition beside the page.
@Test(arguments: [(ReadingMode.verse, false), (.paragraph, false), (.paragraph, true)])
func regularWidthIsOneCappedColumn(mode: ReadingMode, showEnglish: Bool) throws {
    let result = layout(.regular, 1024, mode, showEnglish: showEnglish)
    #expect(result.verses == .stacked)
    let cap = try #require(result.columnCap)
    #expect(cap > 500 && cap < 1024)
    #expect(result.definition == .trailingPanel)
}

/// Worked values: 36 ems of Chinese, which is set a tenth larger than the text size, in
/// whole points.
@Test func columnCapScalesWithTextSize() {
    #expect(layout(.regular, 1366, textSize: 14).columnCap == 554)
    #expect(layout(.regular, 1366, textSize: 20).columnCap == 792)
    #expect(layout(.regular, 1366, textSize: 20, fontScale: 1.25).columnCap == 990)
}

@Test func columnCapNeverExceedsTheWindow() {
    #expect(layout(.regular, 834, textSize: 32).columnCap == 834)
    #expect(layout(.regular, 1366, textSize: 32, fontScale: 1.5).columnCap == 1366)
}

/// Half of a 13-inch iPad in landscape reports regular width at 678 points, too narrow
/// for the iPad layout. The iPad mini in portrait, at 744, is wide enough.
@Test func narrowRegularWindowIsCompact() {
    let narrow = layout(.regular, 678, .verse, showEnglish: true)
    #expect(narrow == layout(.compact, 678, .verse, showEnglish: true))
    #expect(layout(.regular, 744).definition == .trailingPanel)
    #expect(layout(.regular, ReaderLayout.regularWidthThreshold).definition == .trailingPanel)
}

@Test func regularWidthWithEnglishInVerseLayoutIsSideBySide() {
    let result = layout(.regular, 1366, .verse, showEnglish: true)
    #expect(result.verses == .sideBySide)
    #expect(result.definition == .trailingPanel)
}

/// Each column of a side-by-side pair is capped at the readable width, and the pair with
/// the 24-point gap between its columns fits the window.
@Test func sideBySideColumnsShareTheWindow() {
    #expect(layout(.regular, 1366, .verse, showEnglish: true, textSize: 14).columnCap == 554)
    #expect(layout(.regular, 1366, .verse, showEnglish: true, textSize: 20).columnCap == 671)
    #expect(layout(.regular, 1025, .verse, showEnglish: true, textSize: 20).columnCap == 500)
}

/// A regular-width window too narrow for the iPad layout is compact width in every
/// combination, so a narrow Split View window keeps the English under each verse.
@Test(arguments: [ReadingMode.verse, .paragraph], [false, true])
func narrowRegularWindowIsCompactInEveryCombination(mode: ReadingMode, showEnglish: Bool) {
    for windowWidth in [320.0, 507, 678, ReaderLayout.regularWidthThreshold - 1] {
        #expect(layout(.regular, windowWidth, mode, showEnglish: showEnglish)
            == layout(.compact, windowWidth, mode, showEnglish: showEnglish))
    }
}

/// The rows of a page are one column wide, or a side-by-side pair: two columns and the gap.
@Test func rowCapHoldsBothColumnsOfSideBySideVerses() {
    #expect(layout(.regular, 1366, .verse, showEnglish: true, textSize: 20).rowCap == 1366)
    #expect(layout(.regular, 1366, .verse, showEnglish: true, textSize: 14).rowCap == 1132)
    #expect(layout(.regular, 1366, .verse, showEnglish: false, textSize: 20).rowCap == 792)
    #expect(layout(.compact, 393, .verse, showEnglish: true).rowCap == nil)
}

/// Listen has no reading mode or text size; it asks for the definition presentation alone,
/// which follows the same rule as the reader.
@Test func definitionPresentationFollowsTheWindowAlone() {
    #expect(ReaderLayout.definition(width: .compact, windowWidth: 1366) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, windowWidth: 507) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, windowWidth: 699) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, windowWidth: 700) == .trailingPanel)
    #expect(ReaderLayout.definition(width: .regular, windowWidth: 1366) == .trailingPanel)
}
