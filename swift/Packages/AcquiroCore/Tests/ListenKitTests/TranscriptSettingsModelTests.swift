import Foundation
import Testing
@testable import ListenKit
import SettingsKit

@Suite("Transcript settings model")
@MainActor struct TranscriptSettingsModelTests {
    let storage = InMemoryPreferencesStorage()
    var preferences: Preferences { Preferences(storage: storage) }
    let zhCN = TranscriptLocale(identifier: "zh-CN")!

    @Test func successfulSetupTurnsEnglishTranslationOnAndKeepsIt() async throws {
        let translator = FakeTranslator()
        translator.setResourceStatus(.supported)
        let model = TranscriptSettingsModel(preferences: preferences, translator: translator, clock: TestClock())
        await model.checkReadiness(for: zhCN)
        #expect(model.readiness == .downloadRequired)

        #expect(model.beginSetup())
        await model.finishSetup(.succeeded)

        #expect(model.readiness == .ready)
        #expect(model.settings.transcriptShowTranslation)
        #expect(preferences.choices.transcriptShowTranslation == true)
    }

    @Test func cancelledSetupLeavesTranslationOffAndOffersRetry() async {
        let translator = FakeTranslator()
        translator.setResourceStatus(.supported)
        let model = TranscriptSettingsModel(preferences: preferences, translator: translator, clock: TestClock())
        await model.checkReadiness(for: zhCN)

        #expect(model.beginSetup())
        #expect(model.readiness.setupAction == nil)
        await model.finishSetup(.cancelled)

        #expect(model.readiness.setupAction == .retry)
        #expect(model.settings.transcriptShowTranslation == false)
        #expect(storage.data == nil)
    }

    @Test func successfulSetupMakesEnglishAgainForPassagesThatNeededTheDownload() async throws {
        let translator = FakeTranslator()
        let model = TranscriptSettingsModel(preferences: preferences, translator: translator, clock: TestClock())
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)
        let revision = model.translationRevision

        await model.checkReadiness(for: zhCN)
        translator.setResourceStatus(.supported)
        await model.checkReadiness(for: zhCN)
        #expect(model.beginSetup())
        await model.finishSetup(.succeeded)
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)

        #expect(model.translationRevision != revision)
        #expect(translator.requests == ["神爱世人。", "神爱世人。"])
    }

    @Test func changingQualityTranslatesTheLinesAgainInTheNewQuality() async throws {
        let translator = FakeTranslator()
        let model = TranscriptSettingsModel(preferences: preferences, translator: translator, clock: TestClock())
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)
        let revision = model.translationRevision

        await model.setTranslationMode(.fluent)
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)

        #expect(model.translationRevision != revision)
        #expect(translator.detailedRequests.map(\.mode) == [.fast, .fluent])
        #expect(preferences.choices.transcriptTranslationMode == .fluent)
    }

    @Test func aChangeThatCannotBeSavedIsNotShownAndIsReported() {
        let preferences = preferences
        let model = TranscriptSettingsModel(preferences: preferences, translator: FakeTranslator(), clock: TestClock())
        storage.failWrites = true

        model.setChineseSize(26)

        #expect(model.settings.transcriptFontSize == 20)
        #expect(preferences.saveFailure != nil)
    }

    @Test func theQueueFollowsAModeTheImportStored() async throws {
        let translator = FakeTranslator()
        let preferences = preferences
        let model = TranscriptSettingsModel(preferences: preferences, translator: translator, clock: TestClock())
        let revision = model.translationRevision
        var imported = PreferenceChoices()
        imported.transcriptTranslationMode = .fluent
        try preferences.fillNeverChosen(from: imported)

        while model.translationRevision == revision { await Task.yield() }
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)
        #expect(translator.detailedRequests.map(\.mode) == [.fluent])
    }
    @Test func recognitionIsFasterUntilChosenAndAChoiceIsKept() {
        let model = TranscriptSettingsModel(preferences: preferences, translator: FakeTranslator(), clock: TestClock())
        #expect(model.settings.transcriptRecognitionMode == .faster)

        model.setRecognitionMode(.moreAccurate)

        #expect(model.settings.transcriptRecognitionMode == .moreAccurate)
        #expect(TranscriptSettings(preferences.choices).transcriptRecognitionMode == .moreAccurate)
    }

    @Test func anUnknownStoredRecognitionReadsAsFasterAndKeepsTheOtherChoices() throws {
        let stored = #"{"transcriptRecognitionMode":"sharper","transcriptShowPinyin":true}"#
        let preferences = Preferences(storage: InMemoryPreferencesStorage(data: Data(stored.utf8)))
        let settings = TranscriptSettings(preferences.choices)
        #expect(settings.transcriptRecognitionMode == .faster)
        #expect(settings.transcriptShowPinyin)
    }
}
