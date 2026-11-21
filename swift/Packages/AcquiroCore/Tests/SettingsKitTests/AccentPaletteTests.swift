import Foundation
import Testing
@testable import SettingsKit

private let pages: [ReadingTheme] = [.light, .sepia, .dark, .black]

@Test func everyAccentHasShadesOnEveryFixedPage() throws {
    for accent in ReaderAccent.allCases {
        #expect(ReadingTheme.system.accentShades(accent) == nil)
        for theme in pages {
            let shades = try #require(theme.accentShades(accent))
            #expect(try #require(theme.palette(accent: accent)).accent == shades.text)
        }
    }
}

/// The accent paints text and thin glyphs, including small chapter numbers, so it needs the
/// normal-text 4.5:1 everywhere it is drawn. No large-text exception is taken.
@Test func everyAccentReadsOnEverySurfaceOfEveryPage() throws {
    for accent in ReaderAccent.allCases {
        for theme in pages {
            let ratio = try #require(theme.accentTextContrast(accent))
            #expect(ratio >= 4.5, "\(accent) on \(theme): \(ratio)")
        }
    }
}

/// The selected word stays findable and readable: its wash stands off the page and from a
/// search match, body text keeps 4.5:1 on it, and tone colours keep at least
/// the 3.5:1 the classic accents gave them (ink on sepia is the lowest, at 3.59).
@Test func selectedWordWashStaysVisibleOnEveryPage() throws {
    for accent in ReaderAccent.allCases {
        for theme in pages {
            let palette = try #require(theme.palette(accent: accent))
            let wash = try #require(theme.selectionWash(accent))
            let search = SearchHighlight.color(onDarkPage: theme.isDarkPage)
            #expect(wash.difference(from: palette.background) >= 6, "\(accent) wash vs \(theme) page")
            #expect(wash.difference(from: search) >= 9, "\(accent) wash vs search match on \(theme)")
            #expect(palette.text.contrast(with: wash) >= 4.5, "text on \(accent) wash, \(theme)")
            for tone in 1...5 {
                let colour = try #require(ToneColors.color(tone: tone, onDarkPage: theme.isDarkPage))
                #expect(colour.contrast(with: wash) >= 3.5, "tone \(tone) on \(accent) wash, \(theme)")
            }
        }
    }
}

/// On light and sepia pages a pastel washes the selected word in the pastel itself, as its
/// picker chip shows it, and that stronger wash is no harder to read on than the classic and
/// standard washes: every tone colour and the muted pinyin keep at least the contrast they
/// have on the faintest-reading of those on the same page. Elsewhere the wash is the text
/// shade, as before.
@Test func pastelWashIsThePastelAndKeepsToneColoursReadable() throws {
    for theme in pages {
        let palette = try #require(theme.palette())
        let others = ReaderAccent.allCases.filter { $0.family != .pastel }
        let otherWashes = try others.map { try #require(theme.selectionWash($0)) }
        for accent in ReaderAccent.members(of: .pastel) {
            let shades = try #require(theme.accentShades(accent))
            let wash = try #require(theme.accentWash(accent))
            #expect(wash.color == (theme.isDarkPage ? shades.text : shades.swatch), "\(accent) on \(theme)")
            let selection = try #require(theme.selectionWash(accent))
            let marks = [palette.muted] + (1...5).compactMap { ToneColors.color(tone: $0, onDarkPage: theme.isDarkPage) }
            for mark in marks {
                let floor = try #require(otherWashes.map(mark.contrast(with:)).min())
                #expect(mark.contrast(with: selection) >= floor - 0.005, "\(mark) on \(accent) wash, \(theme)")
            }
        }
        for accent in others {
            #expect(theme.accentWash(accent)?.color == theme.accentShades(accent)?.text, "\(accent) on \(theme)")
        }
    }
}

/// Twenty-one accents are only worth offering if each looks different on the page.
@Test func accentsAreDistinctOnEveryPage() throws {
    for theme in pages {
        let accents = ReaderAccent.allCases
        for (i, a) in accents.enumerated() {
            for b in accents[(i + 1)...] {
                let difference = try #require(theme.accentShades(a)).text.difference(from: try #require(theme.accentShades(b)).text)
                #expect(difference >= 10, "\(a) and \(b) on \(theme): \(difference)")
            }
        }
    }
}

@Test func pastelsArePastelInThePickerAndTheirOwnTextOnDarkPages() throws {
    for accent in ReaderAccent.allCases {
        for theme in pages {
            let shades = try #require(theme.accentShades(accent))
            switch accent.family {
            case .pastel:
                #expect(shades.swatch.luminance >= 0.55, "\(accent) swatch is pale")
                #expect(shades.swatch == ReadingTheme.dark.accentShades(accent)?.text)
                if theme.isDarkPage { #expect(shades.text == shades.swatch) }
                else { #expect(shades.text != shades.swatch) }
            case .classic, .standard:
                #expect(shades.swatch == shades.text)
            }
        }
    }
}

@Test func familiesGroupEveryAccent() {
    #expect(ReaderAccent.members(of: .classic) == [.ink, .plum, .teal, .umber, .slate])
    #expect(ReaderAccent.members(of: .standard).count == 8)
    #expect(ReaderAccent.members(of: .pastel).count == 8)
    #expect(ReaderAccent.Family.allCases.flatMap(ReaderAccent.members(of:)) == ReaderAccent.allCases)
    #expect(Set(ReaderAccent.allCases.map(\.rawValue)).count == ReaderAccent.allCases.count)
    #expect(ReaderAccent.allCases.allSatisfy { $0.rawValue == $0.rawValue.lowercased() })
}

/// Flutter's five keep their exact colours, so a migrated reader looks the same.
@Test func classicAccentsKeepFlutterColours() throws {
    let expected: [ReaderAccent: (UInt32, UInt32, UInt32)] = [
        .ink: (0x1C1C1E, 0x2C1A0E, 0xECECF0), .plum: (0x7A3E6E, 0x74355F, 0xD6A2C8),
        .teal: (0x16676F, 0x155E65, 0x7CC6CC), .umber: (0x8A4A28, 0x7C3F20, 0xE1A57E),
        .slate: (0x4A5468, 0x454C5C, 0xAEB8CC),
    ]
    for (accent, (light, sepia, dark)) in expected {
        #expect(ReadingTheme.light.palette(accent: accent)?.accent == SRGBColor(rgb: light))
        #expect(ReadingTheme.sepia.palette(accent: accent)?.accent == SRGBColor(rgb: sepia))
        #expect(ReadingTheme.dark.palette(accent: accent)?.accent == SRGBColor(rgb: dark))
        #expect(ReadingTheme.black.palette(accent: accent)?.accent == SRGBColor(rgb: dark))
    }
}

@Test func flutterImportOfTheClassicFiveIsUnchanged() {
    for name in ["ink", "plum", "teal", "umber", "slate"] {
        let (settings, diagnostics) = LegacyReaderValues.decode(["accent": .string(name)])
        #expect(settings.accent.rawValue == name && diagnostics.isEmpty)
    }
    let (settings, diagnostics) = LegacyReaderValues.decode(["accent": .string("chartreuse")])
    #expect(settings.accent == .teal && diagnostics.map(\.reason) == [.unknownEnum])
}

@MainActor @Test func everyAccentRoundTripsThroughStorage() throws {
    let suite = "accent-roundtrip-\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = UserDefaultsSettingsStore(defaults: defaults)
    for accent in ReaderAccent.allCases {
        var settings = store.load()
        settings.accent = accent
        store.save(settings)
        #expect(defaults.string(forKey: "accent") == accent.rawValue)
        #expect(store.load().accent == accent)
    }
}

/// A name from a newer build reads as the default and stays stored as it was, so upgrading
/// again brings the choice back.
@MainActor @Test func unknownStoredAccentFallsBackWithoutBeingWrittenBack() throws {
    let suite = "accent-unknown-\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("chartreuse", forKey: "accent")
    let store = UserDefaultsSettingsStore(defaults: defaults)
    var settings = store.load()
    #expect(settings.accent == .teal)
    settings.showPinyin = true
    store.save(settings)
    #expect(defaults.string(forKey: "accent") == "chartreuse")
    #expect(store.load().accent == .teal && store.load().showPinyin)
}

@Test func colourMeasuresMatchKnownValues() {
    let white = SRGBColor(rgb: 0xFFFFFF), black = SRGBColor(rgb: 0x000000)
    #expect(abs(white.contrast(with: black) - 21) < 0.001)
    #expect(abs(white.contrast(with: white) - 1) < 0.001)
    #expect(abs(SRGBColor(rgb: 0x767676).contrast(with: white) - 4.54) < 0.01)
    #expect(black.composited(opacity: 0.5, over: white) == SRGBColor(red: 0.5, green: 0.5, blue: 0.5))
    #expect(white.difference(from: white) == 0)
    #expect(abs(white.difference(from: black) - 100) < 0.01)
}
