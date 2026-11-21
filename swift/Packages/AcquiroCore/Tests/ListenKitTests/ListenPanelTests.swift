import Foundation
import Testing
@testable import ListenKit

/// What the Listen tab offers in each state: the Flutter screen's choices
/// (`lib/screens/listen_screen.dart`), with Swift's cancel during preparation and the error
/// actions the issue asks for.
@Suite struct ListenPanelTests {
    let cn = TranscriptLocale(identifier: "zh_CN")!
    let tw = TranscriptLocale(identifier: "zh_TW")!
    let hk = TranscriptLocale(identifier: "yue_HK")!
    let en = TranscriptLocale(identifier: "en_US")!

    func capabilities(_ locales: [TranscriptLocale], supported: Bool = true, reason: String? = nil) -> SpeechCapabilities {
        SpeechCapabilities(supported: supported, reason: reason,
                           locales: locales.map { .init(locale: $0, name: $0.identifier) }, microphoneGranted: true)
    }

    func snapshot(_ status: TranscriptionStatus, session: TranscriptSession? = nil,
                  error: ListenError? = nil, progress: Double? = nil) -> ListenSnapshot {
        ListenSnapshot(sequence: 1, status: status, session: session, error: error, progress: progress)
    }

    var session: TranscriptSession {
        TranscriptSession(id: UUID(), title: "Listening", locale: cn, startedAt: Date(timeIntervalSince1970: 0),
                          segments: [TranscriptSegment(id: "a", text: "你好。", startMs: 0, endMs: 900, isFinal: true)!])
    }

    // MARK: Locales

    @Test func onlyChineseLocalesAreOfferedAndMainlandIsPreferred() {
        let panel = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([en, tw, hk, cn]), chosenLocale: nil)
        #expect(panel.locales.map(\.locale) == [tw, cn])
        #expect(panel.selectedLocale == cn)
    }

    @Test func withoutAMainlandLocaleTheFirstIsSelected() {
        let panel = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([tw]), chosenLocale: nil)
        #expect(panel.selectedLocale == tw)
    }

    @Test func aChosenLocaleIsKeptOnlyWhileTheDeviceOffersIt() {
        let kept = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([cn, tw]), chosenLocale: tw)
        #expect(kept.selectedLocale == tw)
        let gone = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([cn]), chosenLocale: tw)
        #expect(gone.selectedLocale == cn)
    }

    // MARK: Welcome and availability

    @Test func beforeCapabilitiesAreKnownNothingCanStart() {
        let panel = ListenPanel(snapshot: snapshot(.idle), capabilities: nil, chosenLocale: nil)
        #expect(panel.controls == .start(title: "Start listening", enabled: false))
        #expect(panel.unavailableReason == nil)
    }

    @Test func anUnsupportedDeviceSaysWhyAndCannotStart() {
        let panel = ListenPanel(snapshot: snapshot(.idle),
                                capabilities: capabilities([], supported: false, reason: "On-device transcription is unavailable on this device."),
                                chosenLocale: nil)
        #expect(panel.unavailableReason == "On-device transcription is unavailable on this device.")
        #expect(panel.controls == .start(title: "Start listening", enabled: false))
    }

    @Test func aDeviceWithoutMandarinSaysSo() {
        let panel = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([en]), chosenLocale: nil)
        #expect(panel.unavailableReason == "Mandarin transcription is not available on this device.")
        #expect(panel.controls == .start(title: "Start listening", enabled: false))
    }

    // MARK: Recording states

    @Test func idleOffersStartAndAFinishedSessionOffersANewOne() {
        let fresh = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(fresh.controls == .start(title: "Start listening", enabled: true))
        let done = ListenPanel(snapshot: snapshot(.completed, session: session), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(done.controls == .start(title: "New session", enabled: true))
        #expect(done.transcript?.isLive == false)
    }

    @Test func preparingShowsProgressAndCanBeCancelled() {
        let panel = ListenPanel(snapshot: snapshot(.preparing, progress: 0.4), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(panel.controls == .preparing(progress: 0.4, canCancel: true))
        #expect(panel.statusLabel == "Preparing Chinese transcription")
        #expect(panel.transcript == nil)
    }

    @Test func recordingOffersPauseAndStopAndPausedOffersResume() {
        let recording = ListenPanel(snapshot: snapshot(.recording, session: session), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(recording.controls == .recording(paused: false, enabled: true))
        #expect(recording.transcript?.isLive == true)
        let paused = ListenPanel(snapshot: snapshot(.paused, session: session), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(paused.controls == .recording(paused: true, enabled: true))
        #expect(paused.statusLabel == "Paused · microphone off")
    }

    @Test func aCommandInFlightDisablesTheButtons() {
        let recording = ListenPanel(snapshot: snapshot(.recording, session: session), capabilities: capabilities([cn]),
                                    chosenLocale: nil, commandInFlight: true)
        #expect(recording.controls == .recording(paused: false, enabled: false))
        let idle = ListenPanel(snapshot: snapshot(.idle), capabilities: capabilities([cn]), chosenLocale: nil, commandInFlight: true)
        #expect(idle.controls == .start(title: "Start listening", enabled: false))
    }

    @Test func savingAndInterruptedShowTheirStatusWithoutButtons() {
        for status in [TranscriptionStatus.stopping, .interrupted] {
            let panel = ListenPanel(snapshot: snapshot(status, session: session), capabilities: capabilities([cn]), chosenLocale: nil)
            #expect(panel.controls == .saving)
            #expect(panel.statusLabel == status.label)
            #expect(panel.transcript?.isLive == true)
        }
    }

    // MARK: Errors

    @Test func aFailureDuringRecordingKeepsTheTextOnScreenWithTheReason() {
        let error = ListenError(kind: .engine(.audioGap), saveFailure: nil)
        let panel = ListenPanel(snapshot: snapshot(.failed, session: session, error: error), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(panel.transcript?.session.plainText == "你好。")
        #expect(panel.transcript?.isLive == false)
        #expect(panel.notice == ListenPanel.Notice(message: error.message, action: nil))
        #expect(panel.controls == .start(title: "New session", enabled: true))
    }

    @Test func aDeniedMicrophoneOffersSettings() {
        let error = ListenError(kind: .engine(.permissionDenied), saveFailure: nil)
        let panel = ListenPanel(snapshot: snapshot(.failed, error: error), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(panel.notice == ListenPanel.Notice(message: "Microphone access is required. Enable it in iOS Settings.", action: .openSettings))
    }

    @Test func aStartThatFailedBeforeRecordingOffersTryAgain() {
        for kind in [ListenError.Kind.engine(.modelNeedsDownload), .engine(.audioUnavailable("Busy")), .sessionFileUnavailable("Disk full")] {
            let error = ListenError(kind: kind, saveFailure: nil)
            let panel = ListenPanel(snapshot: snapshot(.failed, error: error), capabilities: capabilities([cn]), chosenLocale: nil)
            #expect(panel.notice?.action == .tryAgain)
        }
    }

    @Test func anUnsupportedDeviceOffersNoAction() {
        let error = ListenError(kind: .engine(.deviceUnsupported), saveFailure: nil)
        let panel = ListenPanel(snapshot: snapshot(.failed, error: error), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(panel.notice?.action == nil)
    }

    @Test func anInterruptionIsShownWhileTheSessionSaves() {
        let error = ListenError(kind: .interrupted, saveFailure: nil)
        let panel = ListenPanel(snapshot: snapshot(.interrupted, session: session, error: error), capabilities: capabilities([cn]), chosenLocale: nil)
        #expect(panel.notice == ListenPanel.Notice(message: "Audio was interrupted. Start a new session to resume listening.", action: nil))
    }
}

/// The panel over a real `ListenSession` and the fake engine: what the tab offers as a recording
/// goes through its states, and that the text stays on screen when the engine fails.
@MainActor
@Suite struct ListenPanelSessionTests {
    func panel(_ rig: Rig, commandInFlight: Bool = false) -> ListenPanel {
        ListenPanel(snapshot: rig.session.snapshot, capabilities: SpeechCapabilities(
            supported: true, locales: [.init(locale: .defaultMandarin, name: "Chinese (China mainland)")], microphoneGranted: true),
            chosenLocale: nil, commandInFlight: commandInFlight)
    }

    @Test func aRecordingGoesFromStartThroughPauseAndResumeToANewSession() async throws {
        let rig = Rig()
        #expect(panel(rig).controls == .start(title: "Start listening", enabled: true))
        try await rig.startRecording()
        #expect(panel(rig).controls == .recording(paused: false, enabled: true))
        rig.emit("你们要彼此相爱。", 0, 1800, final: true)
        await rig.wait { $0.session?.segments.count == 1 }
        await rig.session.pause()
        #expect(panel(rig).controls == .recording(paused: true, enabled: true))
        await rig.session.resume()
        #expect(panel(rig).controls == .recording(paused: false, enabled: true))
        await rig.session.stop()
        let done = panel(rig)
        #expect(done.controls == .start(title: "New session", enabled: true))
        #expect(done.transcript?.session.plainText == "你们要彼此相爱。")
        #expect(done.transcript?.isLive == false && done.notice == nil)
    }

    @Test func anEngineFailureKeepsTheCapturedTextWithTheReasonAndOffersANewSession() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("第一句。", 0, 1500, final: true)
        rig.emit("说到一半", 1500, 2000, final: false)
        await rig.wait { $0.session?.segments.count == 2 }
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        let failed = panel(rig)
        #expect(failed.transcript?.session.plainText == "第一句。")
        #expect(failed.notice?.message == "Audio processing fell behind. Recording stopped; this session contains a gap.")
        #expect(failed.notice?.action == nil)
        #expect(failed.controls == .start(title: "New session", enabled: true))
    }

    @Test func aDeniedMicrophoneLeavesNoSessionAndPointsToSettings() async throws {
        let rig = Rig(engine: { $0.prepareError = SpeechEngineError.permissionDenied })
        try await rig.session.start(locale: .defaultMandarin)
        let denied = panel(rig)
        #expect(denied.transcript == nil)
        #expect(denied.notice?.action == .openSettings)
        #expect(denied.controls == .start(title: "Start listening", enabled: true))
    }
}
