import Foundation
import Observation
import Testing
@testable import SettingsKit

@MainActor @Suite struct PreferencesTests {
    @Test func choosingTheDefaultIsRememberedAsAChoice() throws {
        let storage = InMemoryPreferencesStorage()
        let preferences = Preferences(storage: storage)
        #expect(preferences.choices.premiumEnabled == nil)
        try preferences.update { $0.premiumEnabled = false }
        #expect(Preferences(storage: storage).choices.premiumEnabled == false)
    }

    @Test func unreadableBytesAreSetAsideAndEveryFieldStartsNeverChosen() {
        let junk = Data("{".utf8)
        let storage = InMemoryPreferencesStorage(data: junk)
        let preferences = Preferences(storage: storage)
        #expect(preferences.choices == PreferenceChoices() && preferences.setAsideUnreadable)
        #expect(storage.backup == junk && storage.data == nil)
        #expect(!Preferences(storage: storage).setAsideUnreadable)
    }

    @Test func aFieldThatDoesNotDecodeReadsAsNeverChosenAndTheRestIsKept() {
        let record = Data(#"{"accent":"aurora","showPinyin":true,"textSize":40}"#.utf8)
        let preferences = Preferences(storage: InMemoryPreferencesStorage(data: record))
        #expect(preferences.choices.accent == nil && preferences.choices.showPinyin == true)
        #expect(preferences.choices.textSize == TextSize(32) && !preferences.setAsideUnreadable)
    }

    @Test func aFailedSaveChangesNothingAndIsReportedUntilASaveSucceeds() throws {
        let storage = InMemoryPreferencesStorage()
        let preferences = Preferences(storage: storage)
        storage.failWrites = true
        #expect(throws: Preferences.SaveFailed.self) { try preferences.update { $0.showPinyin = true } }
        #expect(preferences.choices.showPinyin == nil && preferences.saveFailure != nil && storage.data == nil)
        storage.failWrites = false
        try preferences.update { $0.showPinyin = true }
        #expect(preferences.saveFailure == nil && Preferences(storage: storage).choices.showPinyin == true)
    }

    @Test func aChangeThatLeavesTheChoicesAsTheyWereWritesNothing() throws {
        let storage = InMemoryPreferencesStorage()
        storage.failWrites = true
        try Preferences(storage: storage).update { $0.showPinyin = nil }
        #expect(storage.data == nil)
    }

    @Test func settingTheReaderViewChoosesOnlyTheFieldsThatChange() throws {
        let preferences = Preferences(storage: InMemoryPreferencesStorage())
        try preferences.update { $0.reader.showPinyin = true }
        var expected = PreferenceChoices()
        expected.showPinyin = true
        #expect(preferences.choices == expected)
    }

    @Test func fillingNeverReplacesAChoice() throws {
        var mine = PreferenceChoices()
        mine.theme = .dark
        let storage = InMemoryPreferencesStorage(mine)
        var imported = PreferenceChoices()
        imported.theme = .sepia
        imported.font = .serif
        let preferences = Preferences(storage: storage)
        storage.failWrites = true
        #expect(throws: Preferences.SaveFailed.self) { try preferences.fillNeverChosen(from: imported) }
        #expect(preferences.saveFailure == nil && preferences.choices == mine)
        storage.failWrites = false
        #expect(try preferences.fillNeverChosen(from: imported) == [.font])
        #expect(Preferences(storage: storage).choices.theme == .dark && preferences.choices.font == .serif)
    }

    @Test func everyFieldRoundTrips() throws {
        var all = PreferenceChoices()
        all.reader = {
            var r = ReaderSettings()
            r.theme = .black; r.accent = .lilac; r.font = .serif; r.textSize = TextSize(30)
            r.englishTextSize = TextSize(15); r.readingMode = .paragraph
            r.showEnglish = true; r.showPinyin = true; r.toneColoring = true
            r.verseOrder = .chineseFirst; r.dictionarySide = .left
            return r
        }()
        all.language = .latin; all.englishVersions = [.asv, .kjv]; all.englishVersionOrder = [.bsb]
        all.blurTranslation = true; all.wordsOfJesus = .red; all.readerGuidanceDismissed = false
        all.transcriptFontSize = TextSize(22); all.transcriptEnglishFontSize = TextSize(18)
        all.transcriptShowPinyin = false; all.transcriptToneColoring = true; all.transcriptShowTranslation = true
        all.transcriptTranslationMode = .fluent; all.transcriptRecognitionMode = .moreAccurate
        all.aiProvider = .deepSeek; all.openAiModel = "a"
        all.deepSeekModel = "b"; all.premiumEnabled = true; all.mandarinVoiceID = "voice"
        #expect(PreferenceField.allCases.allSatisfy { $0.isChosen(in: all) })
        #expect(Preferences(storage: InMemoryPreferencesStorage(all)).choices == all)
    }

    @Test func aSavedChangeIsObserved() throws {
        final class Flag: @unchecked Sendable { var raised = false }
        let preferences = Preferences(storage: InMemoryPreferencesStorage())
        let changed = Flag()
        withObservationTracking { _ = preferences.choices } onChange: { changed.raised = true }
        try preferences.update { $0.showPinyin = true }
        #expect(changed.raised)
    }
}

/// Regular width's column order: English first and the dictionary on the right until chosen, and
/// each choice is kept.
@MainActor @Test func columnOrderDefaultsAndPersists() throws {
    #expect(ReaderSettings().verseOrder == .englishFirst)
    #expect(ReaderSettings().dictionarySide == .right)
    let storage = InMemoryPreferencesStorage()
    let preferences = Preferences(storage: storage)
    try preferences.update { $0.reader.verseOrder = .chineseFirst }
    try preferences.update { $0.reader.dictionarySide = .left }
    let relaunched = ReaderSettings(Preferences(storage: storage).choices)
    #expect(relaunched.verseOrder == .chineseFirst)
    #expect(relaunched.dictionarySide == .left)
    #expect(Preferences(storage: storage).choices.showEnglish == nil)
}
