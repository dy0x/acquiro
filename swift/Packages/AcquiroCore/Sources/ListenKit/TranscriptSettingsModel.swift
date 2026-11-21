import Foundation
import Observation
import SettingsKit

/// The Transcript settings sheet and what the transcript reads: the six settings through
/// `TranscriptSettingsEditor`, applied live, whether Chinese–English is ready offline, and the
/// translation queue every English line shares. Flutter: the transcript providers and
/// `TranscriptReadiness` in `transcript_settings_sheet.dart`.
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

    /// What is stored, or after a write that could not be saved, what the reader chose. The
    /// transcript follows it at once.
    public private(set) var settings = ExtendedSettings()
    public var notice: Notice?
    public private(set) var readiness = TranslationReadiness.checking
    /// Bumped when English already on screen should be made again: setup succeeded, or the
    /// quality changed. English lines key their request on it.
    public private(set) var translationRevision = 0

    /// Shared by every English line, so requests reach the translator one at a time.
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

    /// Reads the settings again. Call after the import from the Flutter app.
    public func reload() async {
        settings = ((try? store.load()) ?? nil) ?? ExtendedSettings()
        await queue.setMode(settings.transcriptTranslationMode)
    }

    // MARK: Settings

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

    /// English made in the other quality is forgotten and the lines on screen are made again.
    public func setTranslationMode(_ mode: TranscriptTranslationMode) async {
        guard mode != settings.transcriptTranslationMode else { return }
        apply(TranscriptSettingsEditor.translationModeKey, .string(mode.rawValue)) { try editor.setTranslationMode(mode) }
        await queue.setMode(mode)
        translationRevision += 1
    }

    /// Saves, and shows the change either way: a setting that cannot be saved still applies until
    /// the app quits, with the notice saying it was not kept.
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

    // MARK: Translation setup

    /// Asks the phone whether Chinese–English is installed. Does nothing while setup runs.
    public func checkReadiness(for locale: TranscriptLocale) async {
        guard readiness != .preparing else { return }
        readiness = .checking
        checkCount += 1
        let mine = checkCount
        let source = TranslationSource(locale)
        let checked = await TranslationReadiness.check(translator, source: source)
        // Setup may have begun, or a later check started (the sheet was reopened): theirs wins.
        guard readiness == .checking, mine == checkCount else { return }
        readiness = checked
        // Installed outside setup (Settings, another app, an earlier run): lines that said
        // "download required" must be made again, or they contradict this row.
        let before = lastCheck[source]
        lastCheck[source] = checked
        if checked == .ready, before != .ready {
            await queue.setupSucceeded()
            translationRevision += 1
        }
    }

    /// The Download or Retry button. Returns whether the sheet should start Apple's prompt.
    public func beginSetup() -> Bool {
        guard readiness.setupAction != nil else { return false }
        readiness = .preparing
        return true
    }

    /// How Apple's prompt ended. Success turns English translation on and makes every line again,
    /// so a "download required" line becomes English.
    public func finishSetup(_ outcome: TranslationSetupOutcome) async {
        guard readiness == .preparing else { return }
        readiness = TranslationReadiness(setup: outcome)
        guard outcome == .succeeded else { return }
        setShowTranslation(true)
        await queue.setupSucceeded()
        translationRevision += 1
    }
}
