import XCTest

final class RecognitionUITests: XCTestCase {
    /// Scripted speech writes only to a scratch folder; this never changes the chosen mode.
    @MainActor func testRecognitionLocksDuringRecordingAndPauseThenUnlocks() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments.append("-ListenScriptedSpeech")
        app.launch()
        addTeardownBlock { @MainActor in
            if app.buttons["Done"].exists { app.buttons["Done"].tap() }
            if app.buttons["recording.stop"].exists { app.buttons["recording.stop"].tap() }
            app.tabBars.buttons["Bible"].tap()
        }
        app.tabBars.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["listen.start"].waitForExistence(timeout: 20))
        assertRecognition(app, enabled: true)
        app.buttons["listen.start"].tap()
        XCTAssertTrue(app.buttons["recording.pauseResume"].waitForExistence(timeout: 10))
        assertRecognition(app, enabled: false)
        app.buttons["recording.pauseResume"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["recording.status"]
            .wait(for: \.label, toEqual: "Paused · microphone off", timeout: 10))
        assertRecognition(app, enabled: false)
        app.buttons["recording.stop"].tap()
        XCTAssertTrue(app.buttons["listen.start"].waitForExistence(timeout: 20))
        assertRecognition(app, enabled: true)
    }

    @MainActor private func assertRecognition(_ app: XCUIApplication, enabled: Bool) {
        app.buttons["listen.settings"].tap()
        let picker = app.buttons["listen.settings.recognition"]
        // The medium sheet virtualizes rows below Reading aids until scrolled.
        for _ in 0..<3 where !picker.exists {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.isEnabled, enabled)
        if !enabled {
            XCTAssertTrue(app.staticTexts["You can change this after the recording ends. It applies to the next one."].exists)
        }
        app.buttons["Done"].tap()
    }
}
