import Foundation
import Testing
import SettingsKit
@testable import MigrationKit

@Suite struct LegacyPreferenceValuesTests {
    private func values(_ format: String) throws -> [String: StoredValue] {
        let data = try fixtureData(format)
        let object = try format == "json" ? JSONSerialization.jsonObject(with: data) : PropertyListSerialization.propertyList(from: data, format: nil)
        return try (object as! [String: Any]).reduce(into: [:]) { result, pair in
            result[String(pair.key.dropFirst("flutter.".count))] = try StoredValue(pair.value)
        }
    }

    @Test(arguments: ["json", "plist"]) func observerFixtureReader(format: String) throws {
        let reader = LegacyReaderValues.decode(try values(format))
        #expect(reader.settings.theme == .sepia && reader.settings.font == .serif)
        #expect(reader.settings.textSize.points == 24 && reader.settings.showPinyin)
        #expect(reader.diagnostics.isEmpty)
    }

    @Test func enumBoundariesAndFallbacks() {
        let themes: [ReadingTheme] = [.system, .light, .sepia, .dark, .black]
        for i in -1...5 {
            let reader = LegacyReaderValues.decode(["themeMode": .number(Double(i))])
            #expect(reader.settings.theme == (themes.indices.contains(i) ? themes[i] : .system))
            let choices = LegacyExtendedValues.decode(["targetLang": .number(Double(i)), "englishBibleVersion": .number(Double(i))]).choices
            #expect(choices.language == (TargetLanguage.allCases.indices.contains(i) ? TargetLanguage.allCases[i] : nil))
            let versions: [Int: EnglishVersion] = [0: .kjv, 1: .asv, 2: .douayRheims, 4: .bsb]
            #expect(choices.englishVersions == versions[i].map { [$0] })
        }
        let (choices, diagnostics) = LegacyExtendedValues.decode([
            "englishBibleVersions": .array([.string("unknown")]), "englishBibleVersion": .number(4),
            "englishBibleVersionOrder": .array([.string("bsb"), .string("bsb")]), "aiProvider": .string("future"),
            "transcriptFontSize": .number(90), "openAiModel": .string("  model  "), "premiumEnabled": .bool(true),
        ])
        #expect(choices.englishVersions == [.kjv])
        #expect(choices.englishVersionOrder == [.bsb, .kjv, .asv, .douayRheims])
        #expect(choices.aiProvider == nil && diagnostics.count == 2)
        #expect(choices.transcriptFontSize == TextSize(32) && choices.openAiModel == "  model  " && choices.premiumEnabled == true)
        #expect(LegacyReaderValues.decode(["themeMode": .bool(true)]).diagnostics.count == 1)
        #expect(LegacyReaderValues.decode(["fontSize": .number(100)]).settings.textSize.points == 32)
    }

    @Test func wrongPrimitiveTypesAndEnumEdges() {
        for i in [-1.0, 0, 1, 2, 1.5] {
            let decoded = LegacyReaderValues.decode(["fontStyle": .number(i), "readingMode": .number(i)])
            #expect(decoded.settings.font == (i == 1 ? .serif : .sans))
            #expect(decoded.settings.readingMode == (i == 1 ? .paragraph : .verse))
            #expect(decoded.diagnostics.count == (i == 0 || i == 1 ? 0 : 2))
        }
        for mode in ["off", "red", "blue", "unknown"] {
            let (choices, diagnostics) = LegacyExtendedValues.decode(["wordsOfJesusMode": .string(mode)])
            #expect(choices.wordsOfJesus?.rawValue == (mode == "unknown" ? nil : mode))
            #expect(diagnostics.count == (mode == "unknown" ? 1 : 0))
        }
        for provider in ["apple", "openAi", "deepSeek", "unknown"] {
            #expect(LegacyExtendedValues.decode(["aiProvider": .string(provider)]).choices.aiProvider?.rawValue == (provider == "unknown" ? nil : provider))
        }
        let (choices, _) = LegacyExtendedValues.decode([
            "transcriptTranslationMode": .string("fluent"), "premiumEnabled": .number(1), "openAiApiKey": .string("synthetic-obsolete"),
        ])
        var expected = PreferenceChoices()
        expected.transcriptTranslationMode = .fluent
        #expect(choices == expected)
    }
}
