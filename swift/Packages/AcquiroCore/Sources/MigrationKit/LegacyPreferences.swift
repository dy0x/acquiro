import Foundation
import SettingsKit

/// The Flutter keys the migration may read. docs/swift-migration.md lists each one.
public enum LegacyKeys {
    public static let prefix = "flutter."
    public static let importable: Set<String> = [
        "themeMode", "accent", "fontStyle", "readingMode", "fontSize", "englishFontSize",
        "parallelMode", "showPinyin", "toneColoring",
        "targetLang", "englishBibleVersions", "englishBibleVersionOrder", "englishBibleVersion",
        "blurTranslation", "wordsOfJesusMode", "readerGuidanceDismissed", "premiumEnabled",
        "transcriptFontSize", "transcriptEnglishFontSize", "transcriptShowPinyin", "transcriptToneColoring",
        "transcriptShowTranslation", "transcriptTranslationMode",
        "aiProvider", "openAiModel", "deepSeekModel", "mandarinVoiceId",
        "savedVerses", "readerBookmarks", "searchHistory",
    ]
    /// Obsolete plaintext credentials. Only their presence is reported; their values are never read.
    public static let obsoleteCredentials: Set<String> = ["openAiApiKey", "deepSeekApiKey", "esvApiKey"]
}

/// Allowlisted Flutter values under their logical (unprefixed) names.
public struct LegacyPreferencesSnapshot: Equatable, Sendable {
    public let values: [String: StoredValue]
    /// Allowlisted keys whose native value is not a plist primitive (Data, Date). Key names only.
    public let unreadableKeys: [String]
    public let obsoleteCredentialKeys: [String]
    /// Other `flutter.` keys. They are neither read nor changed.
    public let otherKeyCount: Int

    public var isEmpty: Bool {
        values.isEmpty && unreadableKeys.isEmpty && obsoleteCredentialKeys.isEmpty && otherKeyCount == 0
    }

    /// `domain` is a persistent domain as UserDefaults returns it. Values are converted
    /// without coercion: CFBoolean stays Boolean and integers stay integers.
    public init(domain: [String: Any]?) {
        var values: [String: StoredValue] = [:], unreadable: [String] = [], obsolete: [String] = [], other = 0
        for (key, value) in domain ?? [:] where key.hasPrefix(LegacyKeys.prefix) {
            let logical = String(key.dropFirst(LegacyKeys.prefix.count))
            if LegacyKeys.obsoleteCredentials.contains(logical) {
                obsolete.append(logical)
            } else if LegacyKeys.importable.contains(logical) {
                if let stored = try? StoredValue(value) { values[logical] = stored } else { unreadable.append(logical) }
            } else {
                other += 1
            }
        }
        self.values = values
        unreadableKeys = unreadable.sorted()
        obsoleteCredentialKeys = obsolete.sorted()
        otherKeyCount = other
    }
}

public protocol LegacyPreferencesSource: Sendable {
    func snapshot() throws -> LegacyPreferencesSnapshot
}

/// Reads the app's own persistent domain, where Flutter's SharedPreferences writes.
/// It never loads global defaults and never writes.
public struct UserDefaultsLegacyPreferencesSource: LegacyPreferencesSource {
    public let domainName: String?
    public init(domainName: String? = Bundle.main.bundleIdentifier) { self.domainName = domainName }
    public func snapshot() throws -> LegacyPreferencesSnapshot {
        LegacyPreferencesSnapshot(domain: domainName.flatMap { UserDefaults.standard.persistentDomain(forName: $0) })
    }
}

/// A serialized domain, such as the committed observer fixtures.
public struct SerializedLegacyPreferencesSource: LegacyPreferencesSource {
    public enum Format: Sendable { case propertyList, json }
    private let data: Data
    private let format: Format
    public init(data: Data, format: Format) { self.data = data; self.format = format }
    public func snapshot() throws -> LegacyPreferencesSnapshot {
        let object = switch format {
        case .propertyList: try PropertyListSerialization.propertyList(from: data, format: nil)
        case .json: try JSONSerialization.jsonObject(with: data)
        }
        guard let domain = object as? [String: Any] else { throw CocoaError(.coderReadCorrupt) }
        return LegacyPreferencesSnapshot(domain: domain)
    }
}
