import Foundation
import SettingsKit
import LibraryKit
import BibleKit

public enum SwiftStoreKeys {
    public static let savedVerses = "library.savedVerses.v1"
    public static let savedWords = "library.savedWords.v1"
    public static let studyTabs = "library.studyTabs.v1"
    public static let studyTabsV2 = "library.studyTabs.v2"
    public static let searchHistory = "library.searchHistory.v1"
    public static let migrationState = "migration.state.v1"
}

@MainActor public struct MigrationDestinations {
    public var preferences: Preferences
    public var savedVerses: any CodableStore<ReferenceCollection>
    public var studyTabs: any CodableStore<ReferenceCollection>
    public var searchHistory: any CodableStore<SearchHistory>

    public init(preferences: Preferences, savedVerses: any CodableStore<ReferenceCollection>,
                studyTabs: any CodableStore<ReferenceCollection>, searchHistory: any CodableStore<SearchHistory>) {
        self.preferences = preferences
        self.savedVerses = savedVerses; self.studyTabs = studyTabs; self.searchHistory = searchHistory
    }

    public static func userDefaults(_ defaults: UserDefaults = .standard, preferences: Preferences) -> Self {
        Self(preferences: preferences,
             savedVerses: UserDefaultsReferenceStore(key: SwiftStoreKeys.savedVerses, defaults: defaults),
             studyTabs: UserDefaultsReferenceStore(key: SwiftStoreKeys.studyTabs, defaults: defaults),
             searchHistory: UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory, defaults: defaults))
    }

    public static func inMemory() -> Self {
        Self(preferences: Preferences(storage: InMemoryPreferencesStorage()), savedVerses: InMemoryReferenceStore(),
             studyTabs: InMemoryReferenceStore(), searchHistory: InMemorySearchHistoryStore())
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
