import Foundation
import Observation
import SettingsKit

@Observable @MainActor public final class TranscriptSettingsModel {
    /// Listen's display settings, read from the preferences each time. A failed save is
    /// reported through `Preferences.saveFailure`.
    public var settings: TranscriptSettings { TranscriptSettings(preferences.choices) }
    public private(set) var readiness = TranslationReadiness.checking
    public private(set) var translationRevision = 0

    @ObservationIgnored public let queue: TranscriptTranslationQueue
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let translator: any Translator
    @ObservationIgnored private var appliedMode: TranscriptTranslationMode
    @ObservationIgnored private var lastCheck: [TranslationSource: TranslationReadiness] = [:]
    @ObservationIgnored private var checkCount = 0

    public init(preferences: Preferences, translator: any Translator, clock: any Clock<Duration> = ContinuousClock()) {
        self.preferences = preferences
        self.translator = translator
        let mode = TranscriptSettings(preferences.choices).transcriptTranslationMode
        appliedMode = mode
        queue = TranscriptTranslationQueue(translator: translator, mode: mode, clock: clock)
        Task { [weak self, preferences] in
            for await mode in Observations({ TranscriptSettings(preferences.choices).transcriptTranslationMode }) {
                guard let self else { return }
                await self.apply(mode)
            }
        }
    }

    public func setChineseSize(_ points: Double) { try? preferences.update { $0.transcriptFontSize = TextSize(points) } }
    public func setEnglishSize(_ points: Double) { try? preferences.update { $0.transcriptEnglishFontSize = TextSize(points) } }
    public func setShowPinyin(_ on: Bool) { try? preferences.update { $0.transcriptShowPinyin = on } }
    public func setToneColoring(_ on: Bool) { try? preferences.update { $0.transcriptToneColoring = on } }
    public func setShowTranslation(_ on: Bool) { try? preferences.update { $0.transcriptShowTranslation = on } }
    /// Applies from the next Start. The sheet disables it while `Listen.canChangeRecognition` is false.
    public func setRecognitionMode(_ mode: TranscriptRecognitionMode) { try? preferences.update { $0.transcriptRecognitionMode = mode } }

    public func setTranslationMode(_ mode: TranscriptTranslationMode) async {
        guard mode != settings.transcriptTranslationMode else { return }
        guard (try? preferences.update({ $0.transcriptTranslationMode = mode })) != nil else { return }
        await apply(mode)
    }

    /// The queue follows the stored mode, whether this screen or the import changed it.
    private func apply(_ mode: TranscriptTranslationMode) async {
        guard mode != appliedMode else { return }
        appliedMode = mode
        await queue.setMode(mode)
        translationRevision += 1
    }

    public func checkReadiness(for locale: TranscriptLocale) async {
        guard readiness != .preparing else { return }
        readiness = .checking
        checkCount += 1
        let mine = checkCount
        let source = TranslationSource(locale)
        let checked = await TranslationReadiness.check(translator, source: source)
        guard readiness == .checking, mine == checkCount else { return }
        readiness = checked
        let before = lastCheck[source]
        lastCheck[source] = checked
        if checked == .ready, before != .ready {
            await queue.setupSucceeded()
            translationRevision += 1
        }
    }

    public func beginSetup() -> Bool {
        guard readiness.setupAction != nil else { return false }
        readiness = .preparing
        return true
    }

    public func finishSetup(_ outcome: TranslationSetupOutcome) async {
        guard readiness == .preparing else { return }
        readiness = TranslationReadiness(setup: outcome)
        guard outcome == .succeeded else { return }
        setShowTranslation(true)
        await queue.setupSucceeded()
        translationRevision += 1
    }
}
