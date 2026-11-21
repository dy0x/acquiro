import Foundation
import Testing
@testable import ListenKit
import SettingsKit

@Suite("Transcript settings model")
@MainActor struct TranscriptSettingsModelTests {
    let store = MemorySettingsStore()
    let zhCN = TranscriptLocale(identifier: "zh-CN")!

    @Test func successfulSetupTurnsEnglishTranslationOnAndKeepsIt() async throws {
        let translator = FakeTranslator()
        translator.setResourceStatus(.supported)
        let model = TranscriptSettingsModel(store: store, translator: translator, clock: TestClock())
        await model.checkReadiness(for: zhCN)
        #expect(model.readiness == .downloadRequired)

        #expect(model.beginSetup())
        await model.finishSetup(.succeeded)

        #expect(model.readiness == .ready)
        #expect(model.settings.transcriptShowTranslation)
        #expect(try store.load()?.transcriptShowTranslation == true)
    }

    @Test func cancelledSetupLeavesTranslationOffAndOffersRetry() async {
        let translator = FakeTranslator()
        translator.setResourceStatus(.supported)
        let model = TranscriptSettingsModel(store: store, translator: translator, clock: TestClock())
        await model.checkReadiness(for: zhCN)

        #expect(model.beginSetup())
        #expect(model.readiness.setupAction == nil) // no second prompt while one is open
        await model.finishSetup(.cancelled)

        #expect(model.readiness.setupAction == .retry)
        #expect(model.settings.transcriptShowTranslation == false)
        #expect(store.value == nil)
    }

    @Test func successfulSetupMakesEnglishAgainForPassagesThatNeededTheDownload() async throws {
        let translator = FakeTranslator()
        let model = TranscriptSettingsModel(store: store, translator: translator, clock: TestClock())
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
        let model = TranscriptSettingsModel(store: store, translator: translator, clock: TestClock())
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)
        let revision = model.translationRevision

        await model.setTranslationMode(.fluent)
        _ = try await model.queue.translate("神爱世人。", locale: zhCN, isFinal: true)

        #expect(model.translationRevision != revision)
        #expect(translator.detailedRequests.map(\.mode) == [.fast, .fluent])
        #expect(try store.load()?.transcriptTranslationMode == .fluent)
    }

    @Test func aChangeThatCannotBeSavedStillAppliesAndSaysSo() {
        store.unreadable = true
        let model = TranscriptSettingsModel(store: store, translator: FakeTranslator(), clock: TestClock())

        model.setChineseSize(26)

        #expect(model.settings.transcriptFontSize == 26)
        #expect(model.notice == .settingsUnreadable)
        #expect(store.value == nil)
    }
}

@MainActor final class MemorySettingsStore: CodableStore {
    var value: ExtendedSettings?
    var unreadable = false
    func load() throws -> ExtendedSettings? {
        if unreadable { throw CocoaError(.coderReadCorrupt) }
        return value
    }
    func save(_ value: ExtendedSettings) throws { self.value = value }
}
