import Foundation
import Testing
@testable import SettingsKit

@MainActor private func isolated(_ body: (UserDefaults, UserDefaultsSettingsStore) throws -> Void) throws {
    let name = "SettingsKitTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    try body(defaults, UserDefaultsSettingsStore(defaults: defaults))
}

@Test @MainActor func defaultsAndRoundTrip() throws {
    try isolated { defaults, store in
        let initial = store.load()
        #expect(initial.theme == .system && initial.font == .system && initial.accent == .teal)
        #expect(initial.textSize.points == 20 && initial.englishTextSize.points == 16)
        #expect(initial.readingMode == .verse)
        #expect(!initial.showEnglish && !initial.showPinyin && !initial.toneColoring)
        #expect(initial.readingPosition == nil)
        var edited = initial
        edited.theme = .black
        edited.font = .serif
        edited.accent = .plum
        edited.textSize = TextSize(28)
        edited.englishTextSize = TextSize(18)
        edited.readingMode = .paragraph
        edited.showEnglish = true
        edited.showPinyin = true
        edited.toneColoring = true
        edited.readingPosition = ReadingPosition(bookAbbr: "Ps", chapter: 150)
        #expect(edited.readingPosition != nil)
        store.save(edited)
        #expect(UserDefaultsSettingsStore(defaults: defaults).load() == edited)
        let memory = InMemorySettingsStore()
        memory.save(edited)
        #expect(memory.load() == edited)
        edited.readingPosition = nil
        store.save(edited)
        #expect(store.load().readingPosition == nil)
    }
}

@Test @MainActor func corruptPreferencesRecoverIndependently() throws {
    try isolated { defaults, store in
        defaults.set("unknown", forKey: "themeMode")
        defaults.set(1, forKey: "fontStyle")
        defaults.set(["bad"], forKey: "accent")
        defaults.set(false, forKey: "readingMode")
        defaults.set("true", forKey: "parallelMode")
        defaults.set(1, forKey: "showPinyin")
        defaults.set(true, forKey: "toneColoring")
        defaults.set(-100, forKey: "fontSize")
        defaults.set(100, forKey: "englishFontSize")
        let recovered = store.load()
        #expect(recovered.theme == .system && recovered.font == .system && recovered.accent == .teal)
        #expect(recovered.readingMode == .verse)
        #expect(!recovered.showEnglish && !recovered.showPinyin && recovered.toneColoring)
        #expect(recovered.textSize.points == 14 && recovered.englishTextSize.points == 32)
        for bad: Any in [true, "22", Double.infinity, Double.nan, [20]] {
            defaults.set(bad, forKey: "fontSize")
            defaults.set(bad, forKey: "englishFontSize")
            #expect(store.load().textSize.points == 20)
            #expect(store.load().englishTextSize.points == 16)
        }
        for bad: [String: Any] in [
            ["bookAbbr": "Nope", "chapter": 1], ["bookAbbr": "Gen", "chapter": 51],
            ["bookAbbr": "John", "chapter": 0], ["bookAbbr": "John", "chapter": true],
            ["bookAbbr": "John", "chapter": 1.5], ["bookAbbr": "John"]
        ] {
            defaults.set(bad, forKey: "readingPosition")
            #expect(store.load().readingPosition == nil)
        }
    }
}

@Test func toneColoursStayReadableOnEveryPage() throws {
    func luminance(_ c: SRGBColor) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue)
    }
    // Tone colours also paint small pinyin, so they need the 4.5:1 of normal-size text.
    for theme in ReadingTheme.allCases where theme != .system {
        let page = try #require(theme.palette()).background
        let dark = luminance(page) < 0.1
        for tone in 1...5 {
            let colour = try #require(ToneColors.color(tone: tone, onDarkPage: dark))
            let a = luminance(colour), b = luminance(page)
            #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4.5, "tone \(tone) on \(theme)")
        }
    }
    #expect(ToneColors.color(tone: 0, onDarkPage: false) == nil)
}

/// Flutter's search_highlight_contrast_test: text, secondary text and every tone colour stay
/// readable on the search wash, and the wash is not the theme's own highlight.
@Test func searchHighlightKeepsTextReadable() throws {
    func luminance(_ c: SRGBColor) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue)
    }
    for theme in ReadingTheme.allCases where theme != .system {
        let palette = try #require(theme.palette())
        let dark = luminance(palette.background) < 0.1
        let wash = SearchHighlight.color(onDarkPage: dark)
        let foregrounds = [palette.text, palette.muted] + (1...5).compactMap { ToneColors.color(tone: $0, onDarkPage: dark) }
        for colour in foregrounds {
            let a = luminance(colour), b = luminance(wash)
            #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4.5, "\(colour) on \(theme)")
        }
        #expect(wash != palette.highlight)
    }
}

/// Switching layout saves only the layout, under Flutter's key and value, and leaves Show
/// English as it was, so switching back to verses brings the English back.
@Test @MainActor func switchingLayoutKeepsShowEnglish() throws {
    try isolated { defaults, store in
        var settings = store.load()
        settings.showEnglish = true
        store.save(settings)
        settings.readingMode = .paragraph
        store.save(settings)
        #expect(defaults.string(forKey: "readingMode") == "paragraph")
        let reloaded = UserDefaultsSettingsStore(defaults: defaults).load()
        #expect(reloaded.readingMode == .paragraph && reloaded.showEnglish)
        settings.readingMode = .verse
        store.save(settings)
        #expect(store.load().readingMode == .verse && store.load().showEnglish)
    }
}
