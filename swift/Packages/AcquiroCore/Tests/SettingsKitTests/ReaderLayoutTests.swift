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
