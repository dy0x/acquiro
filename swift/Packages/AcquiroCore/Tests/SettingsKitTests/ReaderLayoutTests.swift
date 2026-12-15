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
