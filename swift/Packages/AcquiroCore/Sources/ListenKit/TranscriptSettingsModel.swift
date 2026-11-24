import Foundation
import Observation
import SettingsKit

@Observable @MainActor public final class TranscriptSettingsModel {
    public enum Notice: Equatable, Sendable {
        case settingsUnreadable
        case settingsWriteFailed

        public var message: String {
            switch self {
            case .settingsUnreadable: "Your settings could not be read, so this change was not saved."
            case .settingsWriteFailed: "Could not save this change. Try again."
            }
        }
    }

    public private(set) var settings = ExtendedSettings()
    public var notice: Notice?
    public private(set) var readiness = TranslationReadiness.checking
    public private(set) var translationRevision = 0

    @ObservationIgnored public let queue: TranscriptTranslationQueue
    @ObservationIgnored private let store: any CodableStore<ExtendedSettings>
    @ObservationIgnored private let editor: TranscriptSettingsEditor
    @ObservationIgnored private let translator: any Translator
    @ObservationIgnored private var lastCheck: [TranslationSource: TranslationReadiness] = [:]
    @ObservationIgnored private var checkCount = 0

    public init(store: any CodableStore<ExtendedSettings>, translator: any Translator,
                clock: any Clock<Duration> = ContinuousClock()) {
        self.store = store
        editor = TranscriptSettingsEditor(store: store)
        self.translator = translator
        let stored = ((try? store.load()) ?? nil) ?? ExtendedSettings()
        settings = stored
        queue = TranscriptTranslationQueue(translator: translator, mode: stored.transcriptTranslationMode, clock: clock)
    }

    public func reload() async {
        settings = ((try? store.load()) ?? nil) ?? ExtendedSettings()
        await queue.setMode(settings.transcriptTranslationMode)
    }

    public func setChineseSize(_ points: Double) {
        let size = TextSize(points)
        apply(TranscriptSettingsEditor.chineseSizeKey, .number(size.points)) { try editor.setChineseSize(size) }
    }

    public func setEnglishSize(_ points: Double) {
        let size = TextSize(points)
        apply(TranscriptSettingsEditor.englishSizeKey, .number(size.points)) { try editor.setEnglishSize(size) }
    }

    public func setShowPinyin(_ on: Bool) {
        apply(TranscriptSettingsEditor.pinyinKey, .bool(on)) { try editor.setShowPinyin(on) }
    }

    public func setToneColoring(_ on: Bool) {
        apply(TranscriptSettingsEditor.toneColoringKey, .bool(on)) { try editor.setToneColoring(on) }
    }

    public func setShowTranslation(_ on: Bool) {
        apply(TranscriptSettingsEditor.translationKey, .bool(on)) { try editor.setShowTranslation(on) }
    }

    public func setTranslationMode(_ mode: TranscriptTranslationMode) async {
        guard mode != settings.transcriptTranslationMode else { return }
        apply(TranscriptSettingsEditor.translationModeKey, .string(mode.rawValue)) { try editor.setTranslationMode(mode) }
        await queue.setMode(mode)
        translationRevision += 1
    }

    private func apply(_ key: String, _ value: StoredValue, save: () throws -> Void) {
        do {
            try save()
            notice = nil
        } catch TranscriptSettingsEditor.Failure.unreadable {
            notice = .settingsUnreadable
        } catch {
            notice = .settingsWriteFailed
        }
        settings = settings.updating([key: value])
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
