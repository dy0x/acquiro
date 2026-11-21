import XCTest

/// Study tabs (issue 78), on a physical iPhone against the real app and its data. Does not
/// reset the container or touch saved verses. It pins two chapters of Haggai, closes only the
/// tabs it pinned, and puts Reading back on the chapter it found.
final class StudyTabsUITests: XCTestCase {
    private let book = (chinese: "哈该书", english: "Haggai")
    private var pinnedLabels: [String] { ["\(book.english) 1, tab", "\(book.english) 2, tab"] }

    @MainActor func testPinSwitchScrollCloseUndoAndRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        addTeardownBlock { @MainActor in self.closePinnedTabs(app) }
        app.tabBars.buttons["Bible"].tap()
        waitForLoad(app)

        // Start in Reading, remembering where it is so the test can put it back.
        if chip(app, "studyTab.reading").exists { chip(app, "studyTab.reading").tap() }
        let original = currentPassage(app)
        let existing = tabChipCount(app)
        if existing > 6 { throw XCTSkip("Needs room for two tabs; \(existing) are pinned") }
        if pinnedLabels.contains(where: { tabChip(app, label: $0).exists }) {
            throw XCTSkip("\(book.english) 1 or 2 is already a tab; close it first")
        }
        capture("Start")

        // Pin Haggai 1 and Haggai 2 from the verse menu; the reader stays in Reading.
        goTo(app, chapter: 1)
        pinVerse(app, 1)
        XCTAssertTrue(tabChip(app, label: pinnedLabels[0]).waitForExistence(timeout: 5), "No chip for the first pin")
        XCTAssertTrue(chip(app, "studyTab.reading").isSelected, "Pinning must not move the reader")
        goTo(app, chapter: 2)
        pinVerse(app, 1)
        XCTAssertTrue(tabChip(app, label: pinnedLabels[1]).waitForExistence(timeout: 5), "No chip for the second pin")
        XCTAssertEqual(tabChipCount(app), existing + 2)
        capture("Two tabs pinned")

        // Reading goes back to where it was (Haggai 2 on a clean install).
        if let original { goTo(app, chinese: original.chinese, english: original.english, chapter: original.chapter) }
        let readingPassage = currentPassage(app)

        // Switch: the passage title follows the context.
        tabChip(app, label: pinnedLabels[0]).tap()
        assertPassage(app, chapter: 1)
        XCTAssertTrue(tabChip(app, label: pinnedLabels[0]).isSelected)
        capture("Tab Haggai 1")
        chip(app, "studyTab.reading").tap()
        wait(seconds: 0.6)
        XCTAssertEqual(currentPassage(app)?.chapter, readingPassage?.chapter)
        XCTAssertEqual(currentPassage(app)?.chinese, readingPassage?.chinese)
        XCTAssertTrue(chip(app, "studyTab.reading").isSelected)
        tabChip(app, label: pinnedLabels[1]).tap()
        assertPassage(app, chapter: 2)
        capture("Tab Haggai 2")

        // Scroll inside the tab, switch away and back: the same verse is at the top.
        scrollReader(app)
        scrollReader(app)
        wait(seconds: 1.5)
        let scrolled = try XCTUnwrap(topVerse(app), "No verse found at the top")
        XCTAssertNotEqual(scrolled.id, "verse.1", "The scroll did not move past verse 1")
        capture("Scrolled in tab")
        chip(app, "studyTab.reading").tap()
        wait(seconds: 0.8)
        tabChip(app, label: pinnedLabels[1]).tap()
        wait(seconds: 1)
        let restored = try XCTUnwrap(topVerse(app))
        XCTAssertEqual(restored.id, scrolled.id, "Switching back lost the scroll position")
        XCTAssertEqual(restored.minY, scrolled.minY, accuracy: 12, "The verse came back at another depth")
        capture("Back in tab, same verse")

        // Close the active tab: Reading shows, with Undo; Undo brings the tab back, active.
        app.buttons["studyTab.close"].tap()
        let undo = app.buttons["studyTabs.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "No undo after closing")
        XCTAssertFalse(tabChip(app, label: pinnedLabels[1]).exists)
        XCTAssertTrue(chip(app, "studyTab.reading").isSelected, "Closing the active tab must go to Reading")
        capture("Closed with undo")
        undo.tap()
        XCTAssertTrue(tabChip(app, label: pinnedLabels[1]).waitForExistence(timeout: 3), "Undo did not restore the tab")
        wait(seconds: 0.8)
        XCTAssertTrue(tabChip(app, label: pinnedLabels[1]).isSelected, "Undo must restore the active tab")
        assertPassage(app, chapter: 2)
        XCTAssertEqual(try XCTUnwrap(topVerse(app)).id, scrolled.id, "Undo lost the tab's place")
        capture("Undo restored")

        // Relaunch: tabs, the active context and its place survive.
        tabChip(app, label: pinnedLabels[0]).tap()
        assertPassage(app, chapter: 1)
        scrollReader(app)
        wait(seconds: 2.5)
        let beforeRelaunch = try XCTUnwrap(topVerse(app))
        XCUIDevice.shared.press(.home)
        wait(seconds: 1.5)
        app.terminate()
        app.launch()
        app.tabBars.buttons["Bible"].tap()
        waitForLoad(app)
        XCTAssertTrue(tabChip(app, label: pinnedLabels[0]).waitForExistence(timeout: 10), "Tabs did not survive a relaunch")
        XCTAssertTrue(tabChip(app, label: pinnedLabels[1]).exists)
        XCTAssertTrue(tabChip(app, label: pinnedLabels[0]).isSelected, "The active tab did not survive a relaunch")
        assertPassage(app, chapter: 1)
        wait(seconds: 1)
        let afterRelaunch = try XCTUnwrap(topVerse(app))
        XCTAssertEqual(afterRelaunch.id, beforeRelaunch.id, "The tab's place did not survive a relaunch")
        XCTAssertEqual(afterRelaunch.minY, beforeRelaunch.minY, accuracy: 12)
        capture("After relaunch")

        closePinnedTabs(app)
        XCTAssertEqual(tabChipCount(app), existing)
        capture("Cleaned up")
    }

    // MARK: Reader

    @MainActor private func waitForLoad(_ app: XCUIApplication) {
        let reader = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Book, '")).firstMatch
        let list = app.navigationBars["圣经"]
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in reader.exists || list.exists }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 30), .completed, "The Bible did not load")
    }

    /// The passage capsule's book and chapter, or nil on a title page or the book list.
    @MainActor private func currentPassage(_ app: XCUIApplication) -> (chinese: String, english: String, chapter: Int)? {
        let bookButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Book, '")).firstMatch
        let chapterButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter '")).firstMatch
        guard bookButton.exists, chapterButton.exists else { return nil }
        let parts = bookButton.label.components(separatedBy: ", ")
        guard parts.count >= 3, let chapter = Int(chapterButton.label.dropFirst("Chapter ".count)) else { return nil }
        return (parts[1], parts[2...].joined(separator: ", "), chapter)
    }

    @MainActor private func assertPassage(_ app: XCUIApplication, chapter: Int, file: StaticString = #filePath, line: UInt = #line) {
        let title = app.buttons["Book, \(book.chinese), \(book.english)"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Passage title is not \(book.english)", file: file, line: line)
        XCTAssertTrue(app.buttons["Chapter \(chapter)"].waitForExistence(timeout: 5),
                      "Passage title is not chapter \(chapter)", file: file, line: line)
    }

    @MainActor private func goTo(_ app: XCUIApplication, chapter: Int) {
        goTo(app, chinese: book.chinese, english: book.english, chapter: chapter)
    }

    /// Through the passage picker in the reader, or the book list when no reader is open.
    @MainActor private func goTo(_ app: XCUIApplication, chinese: String, english: String, chapter: Int) {
        let bookButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Book, '")).firstMatch
        if bookButton.exists {
            bookButton.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText(english)
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", chinese)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "No \(english) in the passage picker")
            row.tap()
            let chapterButton = app.buttons["\(chinese), chapter \(chapter)"]
            XCTAssertTrue(chapterButton.waitForExistence(timeout: 5))
            chapterButton.tap()
        } else {
            let cell = app.staticTexts[chinese]
            for _ in 0..<12 where !cell.isHittable { app.swipeUp() }
            cell.tap()
            app.buttons["Chapter \(chapter)"].tap()
            app.buttons["Verse 1"].tap()
        }
        XCTAssertTrue(app.buttons["Chapter \(chapter)"].waitForExistence(timeout: 5), "Did not reach \(english) \(chapter)")
        wait(seconds: 0.8)
    }

    /// Holds the verse number's column and chooses Pin as Tab.
    @MainActor private func pinVerse(_ app: XCUIApplication, _ number: Int) {
        let verse = app.descendants(matching: .any)["verse.\(number)"]
        XCTAssertTrue(verse.waitForExistence(timeout: 5))
        // The number's column: 8 pt row padding, then a 28 pt column; the first line's height.
        verse.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 24, dy: 18)).press(forDuration: 1.2)
        var pin = app.buttons["verseAction.pinTab"]
        if !pin.waitForExistence(timeout: 3) { pin = app.buttons["Pin as Tab"] }
        XCTAssertTrue(pin.waitForExistence(timeout: 3), "No Pin as Tab in the verse menu: \(app.debugDescription)")
        capture("Verse menu")
        pin.tap()
        wait(seconds: 0.8)
    }

    /// A slow drag up in the middle of the page, so it scrolls the chapter, not the pager.
    @MainActor private func scrollReader(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// The verse at the top edge under the tab strip on the page on screen, and its top.
    @MainActor private func topVerse(_ app: XCUIApplication) -> (id: String, minY: CGFloat)? {
        let width = app.windows.firstMatch.frame.width
        let edge = chip(app, "studyTab.reading").frame.maxY
        let verses = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'verse.'"))
        return verses.allElementsBoundByIndex
            .map { ($0.identifier, $0.frame) }
            .filter { $0.1.minX >= -1 && $0.1.maxX <= width + 1 && $0.1.maxY > edge + 1 }
            .min { $0.1.maxY < $1.1.maxY }
            .map { ($0.0, $0.1.minY) }
    }

    // MARK: Chips

    @MainActor private func chip(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor private func tabChip(_ app: XCUIApplication, label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'studyTab.' AND label == %@", label)).firstMatch
    }

    @MainActor private func tabChipCount(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'studyTab.' AND identifier != 'studyTab.reading' AND identifier != 'studyTab.close'"
        )).count
    }

    /// Closes the tabs this test pinned, wherever they are, and nothing else.
    @MainActor private func closePinnedTabs(_ app: XCUIApplication) {
        for label in pinnedLabels {
            let tab = tabChip(app, label: label)
            guard tab.exists else { continue }
            if !tab.isSelected { tab.tap(); wait(seconds: 0.6) }
            let close = app.buttons["studyTab.close"]
            if close.waitForExistence(timeout: 3) { close.tap(); wait(seconds: 0.6) }
        }
    }

    // MARK: Support

    @MainActor private func wait(seconds: TimeInterval) {
        let pause = XCTestExpectation(description: "Wait")
        pause.isInverted = true
        _ = XCTWaiter.wait(for: [pause], timeout: seconds)
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
