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

    /// Issue 70: the recording bar on other tabs, recording kept while the app is in the background,
    /// Return to transcript, and Stop from the bar.
    @MainActor func testRecordingBarAndBackground() throws {
        let app = try launchAndStartRecording()
        app.tabBars.buttons["Bible"].tap()
        let returnButton = app.buttons["recording.return"]
        XCTAssertTrue(returnButton.waitForExistence(timeout: 10), "No recording bar: \(app.debugDescription)")
        XCTAssertTrue(returnButton.label.contains("Listening"), returnButton.label)
        capture("Recording bar on Bible")

        // The background audio mode keeps capture running with another app in front.
        XCUIDevice.shared.press(.home)
        wait(seconds: 20)
        app.activate()
        XCTAssertTrue(returnButton.waitForExistence(timeout: 10))
        XCTAssertTrue(returnButton.label.contains("Listening"), "Recording ended in the background: \(returnButton.label)")

        returnButton.tap()
        XCTAssertTrue(app.buttons["listen.stop"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recording.return"].exists, "The bar must hide on Listen")
        capture("Returned to transcript")

        app.tabBars.buttons["Search"].tap()
        let stop = app.buttons["recording.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        stop.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["recording.return"], timeout: 25))
        app.tabBars.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["New session"].waitForExistence(timeout: 10))
        capture("Stopped from the bar")
    }

    @MainActor private func launchAndStartRecording() throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        addTeardownBlock { @MainActor in
            for id in ["listen.stop", "recording.stop"] where app.buttons[id].exists { app.buttons[id].tap() }
        }
        addUIInterruptionMonitor(withDescription: "Microphone permission") { alert in
            for title in ["Allow", "OK"] where alert.buttons[title].exists { alert.buttons[title].tap(); return true }
            return false
        }
        app.tabBars.buttons["Listen"].tap()
        let start = app.buttons["listen.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        app.tap()
        XCTAssertTrue(app.buttons["listen.pauseResume"].waitForExistence(timeout: 180),
                      "Model preparation or microphone start failed: \(app.debugDescription)")
        wait(seconds: 3)
        return app
    }

    @MainActor private func wait(seconds: TimeInterval) {
        let pause = XCTestExpectation(description: "Wait")
        pause.isInverted = true
        _ = XCTWaiter.wait(for: [pause], timeout: seconds)
    }

    @MainActor private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
