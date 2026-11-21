import Foundation

public enum TargetLanguage: String, Codable, CaseIterable, Sendable { case chineseCUV, ancientGreek, hebrew, latin }
public enum EnglishVersion: String, Codable, CaseIterable, Sendable { case kjv, asv, douayRheims, bsb }
public enum WordsOfJesusMode: String, Codable, CaseIterable, Sendable { case off, red, blue }
public enum AIProvider: String, Codable, CaseIterable, Sendable { case apple, openAi, deepSeek }
public enum TranscriptTranslationMode: String, Codable, CaseIterable, Sendable { case fast, fluent }

/// An imported premium flag is a preference, never proof of purchase.
/// Source and diagnostics retain unsupported values even when a fallback is used.
public struct ExtendedSettings: Codable, Equatable, Sendable {
    public private(set) var language: TargetLanguage = .chineseCUV
    public private(set) var englishVersions: [EnglishVersion] = [.kjv]
    public private(set) var englishVersionOrder = EnglishVersion.allCases
    public private(set) var blurTranslation = false
    public private(set) var wordsOfJesus: WordsOfJesusMode = .off
    public private(set) var readerGuidanceDismissed = false
    public private(set) var premiumEnabled = false
    public private(set) var transcriptFontSize = 20.0
    public private(set) var transcriptEnglishFontSize = 16.0
    public private(set) var transcriptShowPinyin = false
    public private(set) var transcriptToneColoring = false
    public private(set) var transcriptShowTranslation = false
    public private(set) var transcriptTranslationMode: TranscriptTranslationMode = .fast
    public private(set) var aiProvider: AIProvider = .apple
    public private(set) var openAiModel = "gpt-5.4-mini"
    public private(set) var deepSeekModel = "deepseek-flash"
    public private(set) var mandarinVoiceId: String?
    public private(set) var source: [String: StoredValue] = [:]
    public private(set) var diagnostics: [StoredDiagnostic] = []
    public init() {}

    /// Plain logical values only. Domain/prefix discovery belongs to the migration runner.
    /// Only allowlisted fields are retained; obsolete plaintext credentials cannot enter this snapshot.
    public init(values: [String: StoredValue]) {
        self.init()
        let keys = ["targetLang", "englishBibleVersions", "englishBibleVersionOrder", "englishBibleVersion",
                    "blurTranslation", "wordsOfJesusMode", "readerGuidanceDismissed", "premiumEnabled",
                    "transcriptFontSize", "transcriptEnglishFontSize", "transcriptShowPinyin", "transcriptToneColoring",
                    "transcriptShowTranslation", "transcriptTranslationMode", "aiProvider", "openAiModel", "deepSeekModel", "mandarinVoiceId"]
        source = values.filter { keys.contains($0.key) }
        func issue(_ key: String, _ reason: UnresolvedReason = .wrongType) {
            if let raw = source[key] { diagnostics.append(.init(field: key, reason: reason, raw: raw)) }
        }
        func boolean(_ key: String) -> Bool {
            guard let raw = source[key] else { return false }
            if case .bool(let b) = raw { return b }; issue(key); return false
        }
        func number(_ key: String, _ fallback: Double) -> Double {
            guard let raw = source[key] else { return fallback }
            if let n = raw.double, n.isFinite { return n }; issue(key); return fallback
        }
        func string(_ key: String, _ fallback: String) -> String {
            guard let raw = source[key] else { return fallback }
            if let s = raw.string { return s }; issue(key); return fallback
        }
        func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            guard let raw = source[key] else { return fallback }
            if let s = raw.string, let value = T(rawValue: s) { return value }
            issue(key, .unknownEnum); return fallback
        }
        if let raw = source["targetLang"] {
            if let i = raw.integer, TargetLanguage.allCases.indices.contains(i) { language = TargetLanguage.allCases[i] }
            else { issue("targetLang", .unknownEnum) }
        }
        func versions(_ key: String) -> [EnglishVersion] {
            guard let raw = source[key] else { return [] }
            guard case .array(let list) = raw else { issue(key); return [] }
            var result: [EnglishVersion] = []
            for item in list {
                if let name = item.string, let v = EnglishVersion(rawValue: name) {
                    if !result.contains(v) { result.append(v) }
                } else { diagnostics.append(.init(field: key, reason: .unknownEnum, raw: item)) }
            }
            return result
        }
        if source["englishBibleVersions"] != nil {
            let selected = versions("englishBibleVersions")
            englishVersions = selected.isEmpty ? [.kjv] : selected
        } else if let raw = source["englishBibleVersion"] {
            switch raw.integer {
            case 1: englishVersions = [.asv]
            case 2: englishVersions = [.douayRheims]
            case 4: englishVersions = [.bsb]
            case 0: break
            default: issue("englishBibleVersion", .unknownEnum)
            }
        }
        let order = versions("englishBibleVersionOrder")
        englishVersionOrder = order + EnglishVersion.allCases.filter { !order.contains($0) }
        blurTranslation = boolean("blurTranslation")
        wordsOfJesus = choice("wordsOfJesusMode", .off)
        readerGuidanceDismissed = boolean("readerGuidanceDismissed")
        premiumEnabled = boolean("premiumEnabled")
        transcriptFontSize = number("transcriptFontSize", 20)
        transcriptEnglishFontSize = number("transcriptEnglishFontSize", 16)
        transcriptShowPinyin = boolean("transcriptShowPinyin")
        transcriptToneColoring = boolean("transcriptToneColoring")
        transcriptShowTranslation = boolean("transcriptShowTranslation")
        transcriptTranslationMode = choice("transcriptTranslationMode", .fast)
        aiProvider = choice("aiProvider", .apple)
        openAiModel = string("openAiModel", "gpt-5.4-mini")
        deepSeekModel = string("deepSeekModel", "deepseek-flash")
        if source["mandarinVoiceId"] != nil { mandarinVoiceId = string("mandarinVoiceId", "") }
    }
}
public typealias UserDefaultsExtendedSettingsStore = UserDefaultsCodableStore<ExtendedSettings>
public typealias InMemoryExtendedSettingsStore = InMemoryCodableStore<ExtendedSettings>

/// Converts logical Flutter values without accessing any legacy preferences domain.
public enum LegacyReaderValues {
    public static func decode(_ values: [String: StoredValue]) -> (settings: ReaderSettings, diagnostics: [StoredDiagnostic]) {
        var result = ReaderSettings(), diagnostics: [StoredDiagnostic] = []
        func indexed<T>(_ key: String, _ options: [T], _ fallback: T) -> T {
            guard let raw = values[key] else { return fallback }
            if let index = raw.integer, options.indices.contains(index) { return options[index] }
            diagnostics.append(.init(field: key, reason: .unknownEnum, raw: raw)); return fallback
        }
        result.theme = indexed("themeMode", [.system, .light, .sepia, .dark, .black], .system)
        result.font = indexed("fontStyle", [.sans, .serif], .sans)
        result.readingMode = indexed("readingMode", [.verse, .paragraph], .verse)
        if let raw = values["accent"] {
            if let name = raw.string, let accent = ReaderAccent(rawValue: name) { result.accent = accent }
            else { diagnostics.append(.init(field: "accent", reason: .unknownEnum, raw: raw)) }
        }
        func size(_ key: String, _ fallback: Double) -> TextSize {
            guard let raw = values[key] else { return TextSize(fallback) }
            guard let number = raw.double, number.isFinite else {
                diagnostics.append(.init(field: key, reason: .wrongType, raw: raw)); return TextSize(fallback)
            }
            let size = TextSize(number)
            if size.points != number { diagnostics.append(.init(field: key, reason: .clamped, raw: raw)) }
            return size
        }
        func boolean(_ key: String) -> Bool {
            guard let raw = values[key] else { return false }
            if case .bool(let b) = raw { return b }
            diagnostics.append(.init(field: key, reason: .wrongType, raw: raw)); return false
        }
        result.textSize = size("fontSize", 20); result.englishTextSize = size("englishFontSize", 16)
        result.showEnglish = boolean("parallelMode"); result.showPinyin = boolean("showPinyin")
        result.toneColoring = boolean("toneColoring")
        return (result, diagnostics)
    }
}

extension ExtendedSettings {
    public init(from decoder: any Decoder) throws {
        self.init(values: try decoder.singleValueContainer().decode([String: StoredValue].self))
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(source)
    }
    /// Applies edits through the same validation boundary used by import callers.
    public func updating(_ changes: [String: StoredValue]) -> Self {
        Self(values: source.merging(changes) { _, new in new })
    }
}

extension ExtendedSettings {
    /// The chosen Mandarin voice, by system identifier. Changes only that key. Other stored keys
    /// the settings model knows keep their values, including ones it could not read. The result is
    /// rebuilt through `init(values:)`, which keeps only the model's own keys.
    public func selectingMandarinVoice(_ id: String) -> Self {
        updating(["mandarinVoiceId": .string(id)])
    }
}

extension CodableStore<ExtendedSettings> {
    /// Saves the chosen Mandarin voice and nothing else. Like the position-only save, this is
    /// a narrow write: the migration treats every stored key as the user's choice. A store
    /// that cannot be read throws and is left untouched, so a corrupt value is never replaced.
    @MainActor public func saveMandarinVoiceID(_ id: String) throws {
        try save((try load() ?? ExtendedSettings()).selectingMandarinVoice(id))
    }
}
