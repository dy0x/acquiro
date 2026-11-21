import Foundation

/// Writes the six Listen settings (`transcriptFontSize`, `transcriptEnglishFontSize`,
/// `transcriptShowPinyin`, `transcriptToneColoring`, `transcriptShowTranslation`,
/// `transcriptTranslationMode`) and nothing else in the extended settings.
///
/// This is the path the Transcript settings sheet saves through, the same one as
/// `AISettingsEditor`: every write starts from what the store holds now and changes one key,
/// so the migration's other stored values survive untouched, including ones this app cannot
/// read. A store that cannot be read is never written. Reading is `ExtendedSettings`, which
/// keeps decoding stored values as before.
@MainActor public struct TranscriptSettingsEditor {
    public enum Failure: Error, Equatable {
        /// The store holds data that does not decode. It was not written.
        case unreadable
        case writeFailed
    }

    public static let chineseSizeKey = "transcriptFontSize"
    public static let englishSizeKey = "transcriptEnglishFontSize"
    public static let pinyinKey = "transcriptShowPinyin"
    public static let toneColoringKey = "transcriptToneColoring"
    public static let translationKey = "transcriptShowTranslation"
    public static let translationModeKey = "transcriptTranslationMode"

    private let store: any CodableStore<ExtendedSettings>

    public init(store: any CodableStore<ExtendedSettings>) { self.store = store }

    /// Sizes use the reader's 14 to 32 point range, as Flutter's transcript sheet does.
    /// The stored number is the base size; the Chinese line is not scaled again here.
    public func setChineseSize(_ size: TextSize) throws(Failure) {
        try write(Self.chineseSizeKey, .number(size.points))
    }

    public func setEnglishSize(_ size: TextSize) throws(Failure) {
        try write(Self.englishSizeKey, .number(size.points))
    }

    public func setShowPinyin(_ show: Bool) throws(Failure) { try write(Self.pinyinKey, .bool(show)) }
    public func setToneColoring(_ on: Bool) throws(Failure) { try write(Self.toneColoringKey, .bool(on)) }
    public func setShowTranslation(_ show: Bool) throws(Failure) { try write(Self.translationKey, .bool(show)) }

    public func setTranslationMode(_ mode: TranscriptTranslationMode) throws(Failure) {
        try write(Self.translationModeKey, .string(mode.rawValue))
    }

    /// Setting what is already stored writes nothing; an explicit choice that matches the
    /// default is stored when no value is, as Flutter stores it.
    private func write(_ key: String, _ value: StoredValue) throws(Failure) {
        let settings: ExtendedSettings
        do { settings = try store.load() ?? ExtendedSettings() } catch { throw .unreadable }
        guard settings.source[key] != value else { return }
        do { try store.save(settings.updating([key: value])) } catch { throw .writeFailed }
    }
}
