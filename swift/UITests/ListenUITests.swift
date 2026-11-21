import XCTest

/// Runs against the real speech stack on a physical iPhone. Does not reset the container,
/// delete transcripts, inject recognizer results, or change permission outside Apple's prompt.
final class ListenUITests: XCTestCase {
    @MainActor func testRealMicrophonePauseResumeStop() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        addTeardownBlock { @MainActor in
            let stop = app.buttons["listen.stop"]
            if stop.exists { stop.tap() }
        }
        addUIInterruptionMonitor(withDescription: "Microphone permission") { alert in
            let allow = alert.buttons["Allow"]
            if allow.exists { allow.tap(); return true }
            let ok = alert.buttons["OK"]
            if ok.exists { ok.tap(); return true }
            return false
        }
        app.tabBars.buttons["Listen"].tap()
        let start = app.buttons["listen.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        XCTAssertTrue(start.isEnabled, "This phone must report a supported Mandarin locale")
        capture("Listen welcome")
        start.tap()
        // Touch once so XCTest handles the system permission interruption, if present.
        app.tap()
        let pause = app.buttons["listen.pauseResume"]
        XCTAssertTrue(pause.waitForExistence(timeout: 180), "Model preparation or microphone start failed: \(app.debugDescription)")
        XCTAssertEqual(pause.label, "Pause listening")
        // A short real capture window permits an audible Mandarin sample during this test.
        // Recognition quality is checked separately from the control assertions.
        let captureWindow = XCTestExpectation(description: "Real microphone capture window")
        captureWindow.isInverted = true
        _ = XCTWaiter.wait(for: [captureWindow], timeout: 10)
        capture("Live microphone")
        pause.tap()
        XCTAssertTrue(app.staticTexts["Paused · microphone off"].waitForExistence(timeout: 15))
        XCTAssertEqual(pause.label, "Resume listening")
        capture("Paused microphone")
        pause.tap()
        XCTAssertTrue(app.staticTexts["Listening"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Bible"].tap()
        app.tabBars.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["listen.stop"].waitForExistence(timeout: 10))
        app.buttons["listen.stop"].tap()
        XCTAssertTrue(app.buttons["New session"].waitForExistence(timeout: 25))
        capture("Completed transcript")
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
