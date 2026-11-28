import Foundation
import Testing
@testable import ListenKit
import SettingsKit

@MainActor
@Suite struct RecognitionModeTests {
    let preferences = Preferences(storage: InMemoryPreferencesStorage())
    var chosen: @MainActor () -> TranscriptRecognitionMode {
        { [preferences] in TranscriptSettings(preferences.choices).transcriptRecognitionMode }
    }

    @Test func theEngineStartsWithTheChosenRecognition() async throws {
        try preferences.update { $0.transcriptRecognitionMode = .moreAccurate }
        let rig = Rig(recognition: chosen)
        try await rig.startRecording()
        #expect(rig.engine.startModes == [.moreAccurate])
    }

    @Test func aRecordingKeepsTheRecognitionItStartedWithAndTheNextOneUsesTheNewChoice() async throws {
        let rig = Rig(recognition: chosen)
        try await rig.startRecordingWithSpeech()
        try preferences.update { $0.transcriptRecognitionMode = .moreAccurate }
        await rig.session.pause()
        await rig.session.resume()
        await rig.session.stop()
        #expect(rig.engine.startModes == [.faster])

        try await rig.startRecording()
        #expect(rig.engine.startModes == [.faster, .moreAccurate])
    }

    @Test func aChoiceMadeWhilePreparingWaitsForTheNextRecording() async throws {
        let gate = Gate()
        let rig = Rig(engine: { $0.prepareGate = gate }, recognition: chosen)
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        try preferences.update { $0.transcriptRecognitionMode = .moreAccurate }
        gate.open()
        try await start.value
        #expect(rig.engine.startModes == [.faster])
    }

    @Test func listenLocksTheChoiceFromPreparingUntilTheTranscriptIsSaved() async throws {
        let stopGate = Gate()
        let rig = ListenRig(engine: { $0.stopGate = stopGate })
        await rig.listen.load()
        #expect(rig.listen.canChangeRecognition)

        await rig.startRecording()
        #expect(!rig.listen.canChangeRecognition)
        await rig.listen.pauseOrResume()
        await rig.wait("for Paused") { rig.listen.status == .paused }
        #expect(!rig.listen.canChangeRecognition)

        rig.say("你好。", 0, 900)
        let stop = Task { await rig.listen.stop() }
        await rig.wait("for Saving") { rig.listen.status == .stopping }
        #expect(!rig.listen.canChangeRecognition)
        stopGate.open()
        await stop.value
        await rig.wait("for Saved") { rig.listen.status == .completed }
        #expect(rig.listen.canChangeRecognition)
    }
}
