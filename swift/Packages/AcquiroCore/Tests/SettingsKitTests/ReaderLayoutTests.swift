import Testing
@testable import SettingsKit

/// The reader's layout at regular width (the trailing panel) or compact width (the bottom sheet),
/// for the width the reader actually has.
private func layout(_ definition: ReaderLayout.Definition, _ available: Double?, _ mode: ReadingMode = .verse,
                    showEnglish: Bool = false, textSize: Double = 20, fontScale: Double = 1) -> ReaderLayout {
    ReaderLayout(definition: definition, availableWidth: available, mode: mode, showEnglish: showEnglish,
                 textSize: TextSize(textSize), fontScale: fontScale)
}

// MARK: Regular or compact width

/// Size class and the whole window decide, so the same rule holds with the panel open or closed.
@Test func definitionFollowsSizeClassAndWindowWidth() {
    #expect(ReaderLayout.definition(width: .compact, availableWidth: 1366, panelOpen: false) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 507, panelOpen: false) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 699, panelOpen: false) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 700, panelOpen: false) == .trailingPanel)
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 1366, panelOpen: false) == .trailingPanel)
}

/// An 834-point iPad window narrows to 474 with the 360-point panel open. Counting the panel back
/// keeps it the panel, rather than flipping to a sheet and back.
@Test func openPanelCountsBackIntoTheWindow() {
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 474, panelOpen: true) == .trailingPanel)
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 474, panelOpen: false) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .regular, availableWidth: 339, panelOpen: true) == .bottomSheet)
    #expect(ReaderLayout.definition(width: .compact, availableWidth: 474, panelOpen: true) == .bottomSheet)
}

/// Before the first measurement the size class alone decides, so a full-screen iPad starts with
/// the panel instead of switching from a sheet on launch.
@Test func unmeasuredWindowFollowsSizeClass() {
    #expect(ReaderLayout.definition(width: .regular, availableWidth: nil, panelOpen: false) == .trailingPanel)
    #expect(ReaderLayout.definition(width: .compact, availableWidth: nil, panelOpen: false) == .bottomSheet)
}

// MARK: Compact width

/// The iPhone guard: compact width is today's reader in every combination.
@Test(arguments: [ReadingMode.verse, .paragraph], [false, true])
func compactWidthIsTodaysLayout(mode: ReadingMode, showEnglish: Bool) {
    for available in [nil, 320.0, 393, 440, 1024] {
        let result = layout(.bottomSheet, available, mode, showEnglish: showEnglish)
        #expect(result.verses == .stacked)
        #expect(result.columnCap == nil)
        #expect(result.rowCap == nil)
    }
}

// MARK: Regular width, one column

/// Regular width without side-by-side verses: one centred column, capped.
@Test(arguments: [(ReadingMode.verse, false), (.paragraph, false), (.paragraph, true)])
func regularWidthIsOneCappedColumn(mode: ReadingMode, showEnglish: Bool) {
    let result = layout(.trailingPanel, 1024, mode, showEnglish: showEnglish)
    #expect(result.verses == .stacked)
    #expect(result.columnCap == 792)
}

/// Worked values: 36 ems of Chinese, which is set a tenth larger than the text size, in
/// whole points.
@Test func columnCapScalesWithTextSize() {
    #expect(layout(.trailingPanel, 1366, textSize: 14).columnCap == 554)
    #expect(layout(.trailingPanel, 1366, textSize: 20).columnCap == 792)
    #expect(layout(.trailingPanel, 1366, textSize: 20, fontScale: 1.25).columnCap == 990)
}

@Test func columnCapNeverExceedsTheAvailableWidth() {
    #expect(layout(.trailingPanel, 834, textSize: 32).columnCap == 834)
    #expect(layout(.trailingPanel, 1366, textSize: 32, fontScale: 1.5).columnCap == 1366)
    // An 834-point window with the panel open.
    #expect(layout(.trailingPanel, 474).columnCap == 474)
}

/// Unmeasured, the cap is the readable width alone; the page's own frame keeps it in the window.
@Test func unmeasuredWidthCapsAtTheReadableWidth() {
    #expect(layout(.trailingPanel, nil).columnCap == 792)
    #expect(layout(.trailingPanel, nil, .verse, showEnglish: true).verses == .sideBySide)
}

// MARK: Regular width, side-by-side verses

@Test func regularWidthWithEnglishInVerseLayoutIsSideBySide() {
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: true).verses == .sideBySide)
}

/// Each side-by-side column holds 24 Chinese ems, 528 points at text size 20, so the pair with
/// its gap is 1080 points: centred with 143-point margins in a 13-inch iPad's 1366-point
/// landscape window. A narrower window shares its width between the columns.
@Test func sideBySideColumnsAreCappedAndShareTheWidth() {
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: true, textSize: 14).columnCap == 370)
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: true, textSize: 20).columnCap == 528)
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: true, textSize: 20, fontScale: 1.25).columnCap == 660)
    #expect(layout(.trailingPanel, 1024, .verse, showEnglish: true, textSize: 20).columnCap == 500)
    #expect(layout(.trailingPanel, 834, .verse, showEnglish: true, textSize: 20).columnCap == 405)
}

/// The rows of a page are one column wide, or a side-by-side pair: two columns and the gap.
@Test func rowCapHoldsBothColumnsOfSideBySideVerses() {
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: true, textSize: 20).rowCap == 1080)
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: true, textSize: 14).rowCap == 764)
    #expect(layout(.trailingPanel, 1024, .verse, showEnglish: true, textSize: 20).rowCap == 1024)
    #expect(layout(.trailingPanel, 1366, .verse, showEnglish: false, textSize: 20).rowCap == 792)
    #expect(layout(.bottomSheet, 393, .verse, showEnglish: true).rowCap == nil)
}

/// Too narrow for two columns of 14 ems (308 points at text size 20, so 640 with the gap), as
/// an 834-point window with the panel open, the verses stack in one capped column. The
/// definition stays in the panel.
@Test func narrowAvailableWidthStacksTheVerses() {
    let stacked = layout(.trailingPanel, 474, .verse, showEnglish: true)
    #expect(stacked.verses == .stacked)
    #expect(stacked.columnCap == 474)
    #expect(layout(.trailingPanel, 639, .verse, showEnglish: true).verses == .stacked)
    #expect(layout(.trailingPanel, 640, .verse, showEnglish: true).verses == .sideBySide)
    // A 13-inch iPad's 1024-point portrait window with the panel open.
    #expect(layout(.trailingPanel, 664, .verse, showEnglish: true).columnCap == 320)
}

// MARK: Recording controls and the transcript column

private func recording(_ width: WidthClass, _ window: Double?, onReader: Bool = true, panelOpen: Bool = false,
                       columnWanted: Bool = true, textSize: Double = 20) -> ReaderLayout.Recording {
    ReaderLayout.recording(width: width, windowWidth: window, onReader: onReader, panelOpen: panelOpen,
                           columnWanted: columnWanted, textSize: TextSize(textSize))
}

/// The iPhone guard: compact width, and a regular-width window under the threshold, keep the bar
/// above the tab bar on every screen.
@Test func compactWidthKeepsTheBottomAccessory() {
    for onReader in [false, true] {
        #expect(recording(.compact, 393, onReader: onReader) == .bottomAccessory)
        #expect(recording(.compact, nil, onReader: onReader) == .bottomAccessory)
        #expect(recording(.regular, 507, onReader: onReader) == .bottomAccessory)
    }
}

/// At regular width the transcript shows beside the reader when wanted. Hidden, or on any other
/// screen, the controls float as an island; only the reader offers to show the column.
@Test func regularWidthShowsTheColumnOnTheReaderAndTheIslandElsewhere() {
    #expect(recording(.regular, 1180) == .transcriptColumn)
    #expect(recording(.regular, nil) == .transcriptColumn)
    #expect(recording(.regular, 1180, columnWanted: false) == .island(offersColumn: true))
    #expect(recording(.regular, 1180, onReader: false) == .island(offersColumn: false))
    #expect(recording(.regular, 1180, onReader: false, columnWanted: false) == .island(offersColumn: false))
}

/// The column is 320 points and leaves the reader at least 14 Chinese ems, 308 points at text
/// size 20. An 11-inch iPad's 834-point portrait window has room for the column alone (514 left);
/// with the 360-point panel open only 154 points would be left, so the column gives way to the
/// definition and returns when it closes.
@Test func theColumnNeedsRoomBesideTheReaderAndTheOpenPanel() {
    #expect(recording(.regular, 834) == .transcriptColumn)
    #expect(recording(.regular, 834, panelOpen: true) == .island(offersColumn: false))
    #expect(recording(.regular, 834, panelOpen: true, columnWanted: false) == .island(offersColumn: false))
    // A 13-inch iPad in portrait keeps all three: 344 points for the reader.
    #expect(recording(.regular, 1024, panelOpen: true) == .transcriptColumn)
    // Larger text needs a wider reader: 14 ems at text size 32 are 493 points.
    #expect(recording(.regular, 1024, panelOpen: true, textSize: 32) == .island(offersColumn: false))
    #expect(recording(.regular, 1180, panelOpen: true, textSize: 32) == .transcriptColumn)
}

/// An iPad Air's 1180-point landscape window with the column and the panel leaves the reader 500
/// points: too narrow for side-by-side verses, so they stack. Without the panel, 860 points keep
/// them side by side.
@Test func versesBesideTheColumnFollowTheReaderRule() {
    #expect(layout(.trailingPanel, 500, .verse, showEnglish: true).verses == .stacked)
    #expect(layout(.trailingPanel, 860, .verse, showEnglish: true).verses == .sideBySide)
}
