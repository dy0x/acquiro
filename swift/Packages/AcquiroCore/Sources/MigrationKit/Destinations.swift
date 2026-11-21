import Foundation
import SettingsKit
import LibraryKit
import BibleKit

/// Reader fields by their Swift key, which is also the Flutter logical key.
public enum ReaderField: String, CaseIterable, Codable, Sendable {
    case themeMode, accent, fontStyle, readingMode, fontSize, englishFontSize, parallelMode, showPinyin, toneColoring

    func matches(_ a: ReaderSettings, _ b: ReaderSettings) -> Bool {
        switch self {
        case .themeMode: a.theme == b.theme
        case .accent: a.accent == b.accent
        case .fontStyle: a.font == b.font
        case .readingMode: a.readingMode == b.readingMode
        case .fontSize: a.textSize == b.textSize
        case .englishFontSize: a.englishTextSize == b.englishTextSize
        case .parallelMode: a.showEnglish == b.showEnglish
        case .showPinyin: a.showPinyin == b.showPinyin
        case .toneColoring: a.toneColoring == b.toneColoring
        }
    }
    func copy(from source: ReaderSettings, to target: inout ReaderSettings) {
        switch self {
        case .themeMode: target.theme = source.theme
        case .accent: target.accent = source.accent
        case .fontStyle: target.font = source.font
        case .readingMode: target.readingMode = source.readingMode
        case .fontSize: target.textSize = source.textSize
        case .englishFontSize: target.englishTextSize = source.englishTextSize
        case .parallelMode: target.showEnglish = source.showEnglish
        case .showPinyin: target.showPinyin = source.showPinyin
        case .toneColoring: target.toneColoring = source.toneColoring
        }
    }
}

/// Reader settings plus which fields Swift has already stored.
@MainActor public protocol ReaderSettingsDestination {
    func load() throws -> (settings: ReaderSettings, initialized: Set<ReaderField>)
    func save(_ settings: ReaderSettings) throws
}

/// A field is initialized once its unprefixed Swift key exists in the domain.
@MainActor public final class UserDefaultsReaderSettingsDestination: ReaderSettingsDestination {
    private let defaults: UserDefaults
    private let store: UserDefaultsSettingsStore
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        store = UserDefaultsSettingsStore(defaults: defaults)
    }
    public func load() throws -> (settings: ReaderSettings, initialized: Set<ReaderField>) {
        (store.load(), Set(ReaderField.allCases.filter { defaults.object(forKey: $0.rawValue) != nil }))
    }
    public func save(_ settings: ReaderSettings) throws { store.saveEveryField(settings) }
}

@MainActor public final class InMemoryReaderSettingsDestination: ReaderSettingsDestination {
    public private(set) var settings: ReaderSettings
    public private(set) var initialized: Set<ReaderField>
    public init(settings: ReaderSettings = ReaderSettings(), initialized: Set<ReaderField> = []) {
        self.settings = settings; self.initialized = initialized
    }
    public func load() throws -> (settings: ReaderSettings, initialized: Set<ReaderField>) { (settings, initialized) }
    public func save(_ settings: ReaderSettings) throws {
        self.settings = settings
        initialized = Set(ReaderField.allCases)
    }
}

/// Swift keys for the stores slice 13 defined.
public enum SwiftStoreKeys {
    public static let extendedSettings = "settings.extended.v1"
    public static let savedVerses = "library.savedVerses.v1"
    public static let studyTabs = "library.studyTabs.v1"
    public static let studyTabsV2 = "library.studyTabs.v2"
    public static let searchHistory = "library.searchHistory.v1"
    public static let migrationState = "migration.state.v1"
}

@MainActor public struct MigrationDestinations {
    public var reader: any ReaderSettingsDestination
    public var extendedSettings: any CodableStore<ExtendedSettings>
    public var savedVerses: any CodableStore<ReferenceCollection>
    public var studyTabs: any CodableStore<ReferenceCollection>
    public var searchHistory: any CodableStore<SearchHistory>

    public init(reader: any ReaderSettingsDestination, extendedSettings: any CodableStore<ExtendedSettings>,
                savedVerses: any CodableStore<ReferenceCollection>, studyTabs: any CodableStore<ReferenceCollection>,
                searchHistory: any CodableStore<SearchHistory>) {
        self.reader = reader; self.extendedSettings = extendedSettings
        self.savedVerses = savedVerses; self.studyTabs = studyTabs; self.searchHistory = searchHistory
    }

    public static func userDefaults(_ defaults: UserDefaults = .standard) -> Self {
        Self(reader: UserDefaultsReaderSettingsDestination(defaults: defaults),
             extendedSettings: UserDefaultsExtendedSettingsStore(key: SwiftStoreKeys.extendedSettings, defaults: defaults),
             savedVerses: UserDefaultsReferenceStore(key: SwiftStoreKeys.savedVerses, defaults: defaults),
             studyTabs: UserDefaultsReferenceStore(key: SwiftStoreKeys.studyTabs, defaults: defaults),
             searchHistory: UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory, defaults: defaults))
    }

    public static func inMemory() -> Self {
        Self(reader: InMemoryReaderSettingsDestination(), extendedSettings: InMemoryExtendedSettingsStore(),
             savedVerses: InMemoryReferenceStore(), studyTabs: InMemoryReferenceStore(), searchHistory: InMemorySearchHistoryStore())
    }
}

extension SeededStudyTabsStore {
    public static func userDefaults(_ defaults: UserDefaults = .standard, bible: BibleKit.Bible) -> SeededStudyTabsStore {
        SeededStudyTabsStore(
            destination: UserDefaultsStudyTabsStore(key: SwiftStoreKeys.studyTabsV2, defaults: defaults),
            legacy: UserDefaultsReferenceStore(key: SwiftStoreKeys.studyTabs, defaults: defaults),
            bible: bible)
    }
}
