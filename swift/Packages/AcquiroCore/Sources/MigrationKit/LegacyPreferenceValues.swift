import Foundation
import SettingsKit

/// Converts the old app's logical reader values without accessing any legacy preferences domain.
public enum LegacyReaderValues {
    /// Each Flutter reader key and the preference it fills.
    public static let fields: [(key: String, field: PreferenceField)] = [
        ("themeMode", .theme), ("accent", .accent), ("fontStyle", .font), ("readingMode", .readingMode),
        ("fontSize", .textSize), ("englishFontSize", .englishTextSize), ("parallelMode", .showEnglish),
        ("showPinyin", .showPinyin), ("toneColoring", .toneColoring),
    ]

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

/// Converts the old app's other logical values. A key that is present and valid becomes a
/// choice; a missing or invalid one stays never chosen, and an invalid one is diagnosed.
public enum LegacyExtendedValues {
    /// Each Flutter key and the preference it fills. Two keys can fill one preference:
    /// `englishBibleVersion` is the single choice older builds stored.
    public static let fields: [String: PreferenceField] = [
        "targetLang": .language, "englishBibleVersions": .englishVersions, "englishBibleVersion": .englishVersions,
        "englishBibleVersionOrder": .englishVersionOrder, "blurTranslation": .blurTranslation,
        "wordsOfJesusMode": .wordsOfJesus, "readerGuidanceDismissed": .readerGuidanceDismissed,
        "premiumEnabled": .premiumEnabled, "transcriptFontSize": .transcriptFontSize,
        "transcriptEnglishFontSize": .transcriptEnglishFontSize, "transcriptShowPinyin": .transcriptShowPinyin,
        "transcriptToneColoring": .transcriptToneColoring, "transcriptShowTranslation": .transcriptShowTranslation,
        "transcriptTranslationMode": .transcriptTranslationMode, "aiProvider": .aiProvider,
        "openAiModel": .openAiModel, "deepSeekModel": .deepSeekModel, "mandarinVoiceId": .mandarinVoiceID,
    ]

    /// An imported premium flag is a preference, never proof of purchase. Obsolete plaintext
    /// credentials are not among the keys, so they cannot enter the result.
    public static func decode(_ values: [String: StoredValue]) -> (choices: PreferenceChoices, diagnostics: [StoredDiagnostic]) {
        var result = PreferenceChoices(), diagnostics: [StoredDiagnostic] = []
        func issue(_ key: String, _ reason: UnresolvedReason = .wrongType) {
            if let raw = values[key] { diagnostics.append(.init(field: key, reason: reason, raw: raw)) }
        }
        func boolean(_ key: String) -> Bool? {
            guard let raw = values[key] else { return nil }
            if case .bool(let b) = raw { return b }; issue(key); return nil
        }
        func size(_ key: String) -> TextSize? {
            guard let raw = values[key] else { return nil }
            if let n = raw.double, n.isFinite { return TextSize(n) }; issue(key); return nil
        }
        func string(_ key: String) -> String? {
            guard let raw = values[key] else { return nil }
            if let s = raw.string { return s }; issue(key); return nil
        }
        func choice<T: RawRepresentable>(_ key: String) -> T? where T.RawValue == String {
            guard let raw = values[key] else { return nil }
            if let s = raw.string, let value = T(rawValue: s) { return value }
            issue(key, .unknownEnum); return nil
        }
        func versions(_ key: String) -> [EnglishVersion]? {
            guard let raw = values[key] else { return nil }
            guard case .array(let list) = raw else { issue(key); return nil }
            var result: [EnglishVersion] = []
            for item in list {
                if let name = item.string, let v = EnglishVersion(rawValue: name) {
                    if !result.contains(v) { result.append(v) }
                } else { diagnostics.append(.init(field: key, reason: .unknownEnum, raw: item)) }
            }
            return result
        }
        if let raw = values["targetLang"] {
            if let i = raw.integer, TargetLanguage.allCases.indices.contains(i) { result.language = TargetLanguage.allCases[i] }
            else { issue("targetLang", .unknownEnum) }
        }
        if let selected = versions("englishBibleVersions") {
            result.englishVersions = selected.isEmpty ? [.kjv] : selected
        } else if let raw = values["englishBibleVersion"] {
            switch raw.integer {
            case 0: result.englishVersions = [.kjv]
            case 1: result.englishVersions = [.asv]
            case 2: result.englishVersions = [.douayRheims]
            case 4: result.englishVersions = [.bsb]
            default: issue("englishBibleVersion", .unknownEnum)
            }
        }
        if let order = versions("englishBibleVersionOrder") {
            result.englishVersionOrder = order + EnglishVersion.allCases.filter { !order.contains($0) }
        }
        result.blurTranslation = boolean("blurTranslation")
        result.wordsOfJesus = choice("wordsOfJesusMode")
        result.readerGuidanceDismissed = boolean("readerGuidanceDismissed")
        result.premiumEnabled = boolean("premiumEnabled")
        result.transcriptFontSize = size("transcriptFontSize")
        result.transcriptEnglishFontSize = size("transcriptEnglishFontSize")
        result.transcriptShowPinyin = boolean("transcriptShowPinyin")
        result.transcriptToneColoring = boolean("transcriptToneColoring")
        result.transcriptShowTranslation = boolean("transcriptShowTranslation")
        result.transcriptTranslationMode = choice("transcriptTranslationMode")
        result.aiProvider = choice("aiProvider")
        result.openAiModel = string("openAiModel")
        result.deepSeekModel = string("deepSeekModel")
        result.mandarinVoiceID = string("mandarinVoiceId")
        return (result, diagnostics)
    }
}
