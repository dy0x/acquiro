import Foundation
import Observation

public enum TargetLanguage: String, Codable, CaseIterable, Sendable { case chineseCUV, ancientGreek, hebrew, latin }
public enum EnglishVersion: String, Codable, CaseIterable, Sendable { case kjv, asv, douayRheims, bsb }
public enum WordsOfJesusMode: String, Codable, CaseIterable, Sendable { case off, red, blue }
public enum AIProvider: String, Codable, CaseIterable, Sendable { case apple, openAi, deepSeek }
public enum TranscriptTranslationMode: String, Codable, CaseIterable, Sendable { case fast, fluent }
/// How Listen asks Apple's transcriber for results. Faster asks for fast results, which Apple
/// documents as trading some accuracy for lower latency; More accurate does not.
public enum TranscriptRecognitionMode: String, Codable, CaseIterable, Sendable { case faster, moreAccurate }

extension ReadingMode: Codable {}
extension ReadingTheme: Codable {}
extension ReaderFont: Codable {}
extension ReaderAccent: Codable {}

extension TextSize: Codable {
    public init(from decoder: any Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(Double.self))
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(points)
    }
}

/// Every preference the reader can choose. nil means never chosen, which is different from
/// choosing the default: the AI switch's on-device default and the migration both depend on it.
/// Defaults live with each feature's view of these choices, such as `ReaderSettings(_:)`.
public struct PreferenceChoices: Equatable, Sendable {
    public var theme: ReadingTheme?
    public var accent: ReaderAccent?
    public var font: ReaderFont?
    public var textSize: TextSize?
    public var englishTextSize: TextSize?
    public var readingMode: ReadingMode?
    public var showEnglish: Bool?
    public var showPinyin: Bool?
    public var toneColoring: Bool?
    public var verseOrder: VerseOrder?
    public var dictionarySide: DictionarySide?

    public var language: TargetLanguage?
    public var englishVersions: [EnglishVersion]?
    public var englishVersionOrder: [EnglishVersion]?
    public var blurTranslation: Bool?
    public var wordsOfJesus: WordsOfJesusMode?
    public var readerGuidanceDismissed: Bool?

    public var transcriptFontSize: TextSize?
    public var transcriptEnglishFontSize: TextSize?
    public var transcriptShowPinyin: Bool?
    public var transcriptToneColoring: Bool?
    public var transcriptShowTranslation: Bool?
    public var transcriptTranslationMode: TranscriptTranslationMode?
    public var transcriptRecognitionMode: TranscriptRecognitionMode?

    public var aiProvider: AIProvider?
    public var openAiModel: String?
    public var deepSeekModel: String?
    public var premiumEnabled: Bool?

    public var mandarinVoiceID: String?

    public init() {}

    /// Copies every field `imported` sets into this value where this value has never been
    /// chosen. Returns the fields it copied.
    public mutating func fillNeverChosen(from imported: PreferenceChoices) -> Set<PreferenceField> {
        var filled: Set<PreferenceField> = []
        for field in PreferenceField.allCases where !field.isChosen(in: self) && field.isChosen(in: imported) {
            field.copy(from: imported, to: &self)
            filled.insert(field)
        }
        return filled
    }
}

/// One field of `PreferenceChoices`. Its raw value is the field's name in the stored record.
public enum PreferenceField: String, CaseIterable, CodingKey, Sendable {
    case theme, accent, font, textSize, englishTextSize, readingMode, showEnglish, showPinyin, toneColoring
    case verseOrder, dictionarySide
    case language, englishVersions, englishVersionOrder, blurTranslation, wordsOfJesus, readerGuidanceDismissed
    case transcriptFontSize, transcriptEnglishFontSize, transcriptShowPinyin, transcriptToneColoring
    case transcriptShowTranslation, transcriptTranslationMode, transcriptRecognitionMode
    case aiProvider, openAiModel, deepSeekModel, premiumEnabled
    case mandarinVoiceID

    public func isChosen(in choices: PreferenceChoices) -> Bool { access.isChosen(choices) }
    public func matches(_ a: PreferenceChoices, _ b: PreferenceChoices) -> Bool { access.matches(a, b) }
    public func copy(from source: PreferenceChoices, to target: inout PreferenceChoices) { access.copy(source, &target) }

    fileprivate var access: Access {
        switch self {
        case .theme: Access(\.theme)
        case .accent: Access(\.accent)
        case .font: Access(\.font)
        case .textSize: Access(\.textSize)
        case .englishTextSize: Access(\.englishTextSize)
        case .readingMode: Access(\.readingMode)
        case .showEnglish: Access(\.showEnglish)
        case .showPinyin: Access(\.showPinyin)
        case .toneColoring: Access(\.toneColoring)
        case .verseOrder: Access(\.verseOrder)
        case .dictionarySide: Access(\.dictionarySide)
        case .language: Access(\.language)
        case .englishVersions: Access(\.englishVersions)
        case .englishVersionOrder: Access(\.englishVersionOrder)
        case .blurTranslation: Access(\.blurTranslation)
        case .wordsOfJesus: Access(\.wordsOfJesus)
        case .readerGuidanceDismissed: Access(\.readerGuidanceDismissed)
        case .transcriptFontSize: Access(\.transcriptFontSize)
        case .transcriptEnglishFontSize: Access(\.transcriptEnglishFontSize)
        case .transcriptShowPinyin: Access(\.transcriptShowPinyin)
        case .transcriptToneColoring: Access(\.transcriptToneColoring)
        case .transcriptShowTranslation: Access(\.transcriptShowTranslation)
        case .transcriptTranslationMode: Access(\.transcriptTranslationMode)
        case .transcriptRecognitionMode: Access(\.transcriptRecognitionMode)
        case .aiProvider: Access(\.aiProvider)
        case .openAiModel: Access(\.openAiModel)
        case .deepSeekModel: Access(\.deepSeekModel)
        case .premiumEnabled: Access(\.premiumEnabled)
        case .mandarinVoiceID: Access(\.mandarinVoiceID)
        }
    }

    fileprivate struct Access {
        let isChosen: (PreferenceChoices) -> Bool
        let matches: (PreferenceChoices, PreferenceChoices) -> Bool
        let copy: (PreferenceChoices, inout PreferenceChoices) -> Void
        let encode: (PreferenceChoices, inout KeyedEncodingContainer<PreferenceField>, PreferenceField) throws -> Void
        let decode: (KeyedDecodingContainer<PreferenceField>, PreferenceField, inout PreferenceChoices) -> Void

        init<Value: Codable & Equatable & Sendable>(_ path: WritableKeyPath<PreferenceChoices, Value?>) {
            isChosen = { $0[keyPath: path] != nil }
            matches = { $0[keyPath: path] == $1[keyPath: path] }
            copy = { source, target in target[keyPath: path] = source[keyPath: path] }
            encode = { choices, container, key in try container.encodeIfPresent(choices[keyPath: path], forKey: key) }
            decode = { container, key, choices in
                choices[keyPath: path] = (try? container.decodeIfPresent(Value.self, forKey: key)) ?? nil
            }
        }
    }
}

/// A field that does not decode, such as an accent from a newer build, reads as never chosen;
/// the rest of the record is kept.
extension PreferenceChoices: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: PreferenceField.self)
        self.init()
        for field in PreferenceField.allCases { field.access.decode(container, field, &self) }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: PreferenceField.self)
        for field in PreferenceField.allCases { try field.access.encode(self, &container, field) }
    }
}

/// Where the preferences record is kept. It holds bytes and knows nothing about preferences.
@MainActor public protocol PreferencesStorage {
    /// The stored bytes, or nil when nothing is stored.
    func read() -> Data?
    func write(_ data: Data) throws
    /// Moves whatever is stored to a backup, leaving nothing stored.
    func setAside()
}

@MainActor public final class UserDefaultsPreferencesStorage: PreferencesStorage {
    public static let key = "preferences.v1"
    public static let backupKey = "preferences.v1.unreadable"
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func read() -> Data? {
        guard let raw = defaults.object(forKey: Self.key) else { return nil }
        return raw as? Data ?? Data()
    }
    public func write(_ data: Data) throws { defaults.set(data, forKey: Self.key) }
    public func setAside() {
        defaults.set(defaults.object(forKey: Self.key), forKey: Self.backupKey)
        defaults.removeObject(forKey: Self.key)
    }
}

@MainActor public final class InMemoryPreferencesStorage: PreferencesStorage {
    public private(set) var data: Data?
    public private(set) var backup: Data?
    public var failWrites = false
    public init(data: Data? = nil) { self.data = data }
    public init(_ choices: PreferenceChoices) { data = try? JSONEncoder().encode(choices) }

    public func read() -> Data? { data }
    public func write(_ data: Data) throws {
        if failWrites { throw CocoaError(.fileWriteUnknown) }
        self.data = data
    }
    public func setAside() {
        backup = data
        data = nil
    }
}

/// The reader's stored choices, and the single source of truth for them. Feature models read
/// `choices` and keep no copy, so a change from any screen or from the migration shows
/// everywhere through observation.
///
/// Reads never fail: stored bytes that do not decode are set aside at launch and every field
/// starts as never chosen. Only a save can fail, and then nothing changes.
@Observable @MainActor public final class Preferences {
    public struct SaveFailed: Error, Equatable {
        public init() {}
        public var message: String { "Could not save this change. Try again." }
    }

    public private(set) var choices: PreferenceChoices
    /// The last failed save from `update`, until it is dismissed or a later save succeeds.
    public private(set) var saveFailure: SaveFailed?
    /// The stored record could not be read at launch and was set aside.
    public let setAsideUnreadable: Bool

    @ObservationIgnored private let storage: any PreferencesStorage

    public init(storage: any PreferencesStorage) {
        self.storage = storage
        guard let data = storage.read() else {
            choices = PreferenceChoices()
            setAsideUnreadable = false
            return
        }
        if let decoded = try? JSONDecoder().decode(PreferenceChoices.self, from: data) {
            choices = decoded
            setAsideUnreadable = false
        } else {
            storage.setAside()
            choices = PreferenceChoices()
            setAsideUnreadable = true
        }
    }

    /// Applies `change` to a copy and saves the result in one write. `choices` changes only once
    /// the save succeeds. A change that leaves the choices as they were writes nothing.
    @discardableResult
    public func update<Result>(_ change: (inout PreferenceChoices) -> Result) throws(SaveFailed) -> Result {
        var edited = choices
        let result = change(&edited)
        do { try save(edited) } catch {
            saveFailure = error
            throw error
        }
        saveFailure = nil
        return result
    }

    /// For the migration: copies `imported` into fields that were never chosen and returns
    /// the fields it filled. A choice the reader already made is never replaced. A failure is
    /// reported to the caller, not through `saveFailure`.
    @discardableResult
    public func fillNeverChosen(from imported: PreferenceChoices) throws(SaveFailed) -> Set<PreferenceField> {
        var edited = choices
        let filled = edited.fillNeverChosen(from: imported)
        try save(edited)
        return filled
    }

    public func dismissSaveFailure() { saveFailure = nil }

    private func save(_ edited: PreferenceChoices) throws(SaveFailed) {
        guard edited != choices else { return }
        do { try storage.write(JSONEncoder().encode(edited)) } catch { throw SaveFailed() }
        choices = edited
    }
}
