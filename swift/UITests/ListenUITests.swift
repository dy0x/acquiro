import XCTest

final class ListenUITests: XCTestCase {
    @MainActor func testRealMicrophonePauseResumeStop() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        addTeardownBlock { @MainActor in
            let stop = app.buttons["recording.stop"]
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
        let pause = app.buttons["recording.pauseResume"]
        XCTAssertTrue(pause.waitForExistence(timeout: 180), "Model preparation or microphone start failed: \(app.debugDescription)")
        XCTAssertEqual(pause.label, "Pause listening")
        let captureWindow = XCTestExpectation(description: "Real microphone capture window")
        captureWindow.isInverted = true
        _ = XCTWaiter.wait(for: [captureWindow], timeout: 10)
        capture("Live microphone")
        pause.tap()
        let status = app.descendants(matching: .any)["recording.status"]
        XCTAssertTrue(status.wait(for: \.label, toEqual: "Paused · microphone off", timeout: 15), status.label)
        XCTAssertEqual(pause.label, "Resume listening")
        capture("Paused microphone")
        pause.tap()
        XCTAssertTrue(status.wait(for: \.label, toEqual: "Listening", timeout: 15), status.label)
        app.tabBars.buttons["Bible"].tap()
        app.tabBars.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["recording.stop"].waitForExistence(timeout: 10))
        app.buttons["recording.stop"].tap()
        XCTAssertTrue(app.buttons["listen.start"].waitForExistence(timeout: 25))
        capture("Completed transcript")
    }

    @MainActor func testRecordingBarAndBackground() throws {
        let app = try launchAndStartRecording()
        app.tabBars.buttons["Bible"].tap()
        let returnButton = app.buttons["recording.return"]
        XCTAssertTrue(returnButton.waitForExistence(timeout: 10), "No recording bar: \(app.debugDescription)")
        XCTAssertTrue(returnButton.label.contains("Listening"), returnButton.label)
        capture("Recording bar on Bible")

        XCUIDevice.shared.press(.home)
        wait(seconds: 20)
        app.activate()
        XCTAssertTrue(returnButton.waitForExistence(timeout: 10))
        XCTAssertTrue(returnButton.label.contains("Listening"), "Recording ended in the background: \(returnButton.label)")

        returnButton.tap()
        XCTAssertTrue(app.buttons["recording.pauseResume"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recording.return"].exists, "The bar must not offer Return on Listen")
        capture("Returned to transcript")

        app.tabBars.buttons["Search"].tap()
        let stop = app.buttons["recording.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        stop.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["recording.return"], timeout: 25))
        app.tabBars.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["listen.start"].waitForExistence(timeout: 10))
        capture("Stopped from the bar")
    }

    /// Uses the debug scripted engine, so no speech or microphone is needed and nothing is saved to Saved Transcripts.
    @MainActor func testReturnToLiveFollowsStopsAndResumes() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments.append("-ListenScriptedSpeech")
        app.launch()
        addTeardownBlock { @MainActor in
            if app.buttons["recording.stop"].exists { app.buttons["recording.stop"].tap() }
            app.tabBars.buttons["Bible"].tap()
        }
        app.tabBars.buttons["Listen"].tap()
        let start = app.buttons["listen.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        XCTAssertTrue(app.buttons["recording.pauseResume"].waitForExistence(timeout: 10))
        wait(seconds: 12)

        let transcript = app.scrollViews["listen.transcript"]
        let returnToLive = app.buttons["listen.returnToLive"]
        XCTAssertFalse(returnToLive.exists, "Following must not offer Return to live")

        drag(transcript, from: 0.35, to: 0.7)
        XCTAssertTrue(returnToLive.waitForExistence(timeout: 3), "Scrolling up must stop following")
        wait(seconds: 2)
        XCTAssertTrue(returnToLive.label.contains("new line"), returnToLive.label)
        capture("Return to live with new lines")

        returnToLive.tap()
        XCTAssertTrue(waitForDisappearance(of: returnToLive, timeout: 3), "Return to live must hide after the jump")
        wait(seconds: 3)
        XCTAssertFalse(returnToLive.exists, "Following must carry on after the jump")

        drag(transcript, from: 0.7, to: 0.2, fast: true)
        wait(seconds: 3)
        XCTAssertFalse(returnToLive.exists, "A fling at the bottom while text arrives must keep following")

        drag(transcript, from: 0.35, to: 0.7)
        XCTAssertTrue(returnToLive.waitForExistence(timeout: 3))
        // Scripted lines outpace scrolling; paused is still live, so this still tests resuming.
        app.buttons["recording.pauseResume"].tap()
        for _ in 0..<4 { drag(transcript, from: 0.7, to: 0.2, fast: true) }
        XCTAssertTrue(waitForDisappearance(of: returnToLive, timeout: 5), "Scrolling back to the bottom must resume following")
        capture("Following resumed at the bottom")
    }

    @MainActor func testTranscriptPreviousNextAndReveal() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments.append("-ListenScriptedSpeech")
        app.launch()
        addTeardownBlock { @MainActor in
            if app.buttons["Close definition"].exists { app.buttons["Close definition"].tap() }
            if app.buttons["recording.stop"].exists { app.buttons["recording.stop"].tap() }
            app.tabBars.buttons["Bible"].tap()
        }
        app.tabBars.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["listen.start"].waitForExistence(timeout: 20))
        app.buttons["listen.start"].tap()
        XCTAssertTrue(app.buttons["recording.pauseResume"].waitForExistence(timeout: 10))
        wait(seconds: 12)
        app.buttons["recording.pauseResume"].tap()
        let transcript = app.scrollViews["listen.transcript"]
        for _ in 0..<8 { drag(transcript, from: 0.3, to: 0.8, fast: true) }
        let firstLine = transcript.otherElements["起初神创造天地。"].firstMatch
        XCTAssertTrue(firstLine.waitForExistence(timeout: 5), app.debugDescription)
        firstLine.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
        let next = app.buttons["Next word"]
        let previous = app.buttons["Previous word"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["起初"].exists, app.debugDescription)
        XCTAssertFalse(previous.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts["神"].exists, app.debugDescription)
        previous.tap()
        XCTAssertTrue(app.staticTexts["起初"].exists)
        capture("Transcript same-line previous reveal")
        for word in ["神", "创造", "天地", "地"] {
            XCTAssertTrue(next.isEnabled)
            next.tap()
            XCTAssertTrue(app.staticTexts[word].exists, "Expected \(word): \(app.debugDescription)")
        }
        capture("Transcript cross-line next reveal")
        previous.tap()
        XCTAssertTrue(app.staticTexts["天地"].exists)
        capture("Transcript cross-line previous reveal")
        app.buttons["Characters"].tap()
        XCTAssertTrue(app.staticTexts["Radical"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        capture("Transcript Characters smoke")
        app.buttons["Close definition"].tap()
        XCTAssertTrue(app.buttons["listen.returnToLive"].waitForExistence(timeout: 5))
        XCTAssertTrue(firstLine.isHittable)
    }

    @MainActor func testReaderSettingsAndAccentReadOnly() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments.append("-ListenScriptedSpeech")
        app.launch()
        addTeardownBlock { @MainActor in
            if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        }
        app.tabBars.buttons["Bible"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reader settings")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Reading aids"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "Pinyin")).firstMatch.exists)
        capture("Reader settings first section")
        let accent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Accent")).firstMatch
        for _ in 0..<3 where !accent.isHittable { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(accent.isHittable, app.debugDescription)
        accent.tap()
        XCTAssertTrue(app.navigationBars["Accent"].waitForExistence(timeout: 5))
        capture("Reader Accent page")
    }

    @MainActor private func launchAndStartRecording() throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        addTeardownBlock { @MainActor in
            if app.buttons["recording.stop"].exists { app.buttons["recording.stop"].tap() }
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
        XCTAssertTrue(app.buttons["recording.pauseResume"].waitForExistence(timeout: 180),
                      "Model preparation or microphone start failed: \(app.debugDescription)")
        wait(seconds: 3)
        return app
    }

    /// Drags inside the element between vertical fractions of its height. Not `swipeDown()`: the transcript fills
    /// the screen, and a swipe starting near its top edge opened Control Center.
    @MainActor private func drag(_ element: XCUIElement, from start: CGFloat, to end: CGFloat, fast: Bool = false) {
        let origin = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
        let target = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end))
        origin.press(forDuration: 0.05, thenDragTo: target, withVelocity: fast ? .fast : .default, thenHoldForDuration: 0)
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
