import SettingsKit
import SwiftUI

extension View {
    func readerSettingsButton() -> some View { modifier(ReaderSettingsButton()) }
}

private struct ReaderSettingsButton: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.readerColors) private var colors
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isPresented = true } label: {
                        Label("Reader settings", systemImage: "slider.horizontal.3")
                            .overlay(alignment: .topTrailing) {
                                if model.showsMigrationBadge {
                                    Circle().fill(colors.accent).frame(width: 8, height: 8).offset(x: 3, y: -3)
                                }
                            }
                    }
                    .accessibilityLabel(model.showsMigrationBadge ? "Reader settings, needs attention" : "Reader settings")
                }
            }
            .sheet(coveringLookup: $isPresented) { ReaderSettingsSheet(regularWidth: sizeClass == .regular) }
    }
}

enum SettingsRoute: Hashable {
    case accent
    case migration
}

struct ReaderSettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.dismiss) private var dismiss
    /// Whether the window behind the sheet is regular width, the only place the column order
    /// matters. Read outside the sheet, whose own size class can differ on iPad.
    let regularWidth: Bool

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        NavigationStack {
            Form {
                PreferencesSaveNotice()
                Section("Reading aids") {
                    if model.settings.readingMode == .verse {
                        Toggle(isOn: setting(\.showEnglish)) {
                            Text("Show English")
                            Text("Under every verse. When off, tap a verse to see its English.")
                        }
                    }
                    Toggle(isOn: setting(\.showPinyin)) {
                        Text("Pinyin")
                        Text("Pronunciation above the Chinese characters.")
                    }
                    Toggle(isOn: setting(\.toneColoring)) {
                        Text("Tone colouring")
                        ToneSamples(dark: colors.isDark)
                    }
                }
                .listRowBackground(grouped?.row)

                Section("Appearance") {
                    SwatchGrid(options: ReadingTheme.allCases, selection: setting(\.theme), rowColor: rowColor(grouped)) { theme in
                        ThemeSwatch(theme: theme)
                    } label: { $0.title }
                    NavigationLink(value: SettingsRoute.accent) {
                        LabeledContent("Accent") {
                            HStack(spacing: 8) {
                                Circle().fill(accentSwatch(model.settings.accent))
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().strokeBorder(colors.border, lineWidth: 0.5))
                                Text(model.settings.accent.title)
                            }
                        }
                    }
                }
                .listRowBackground(grouped?.row)

                Section("Text size") {
                    SizeStepper(title: "Chinese", size: setting(\.textSize))
                    SizeStepper(title: "English", size: setting(\.englishTextSize))
                }
                .listRowBackground(grouped?.row)

                Section("Chinese font") {
                    Picker("Chinese font", selection: setting(\.font)) {
                        ForEach(ReaderFont.allCases, id: \.self) { FontOption(font: $0).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                .listRowBackground(grouped?.row)

                Section {
                    Picker("English version", selection: Binding { model.reader?.englishVersion ?? .kjv } set: { model.reader?.chooseEnglish($0) }) {
                        ForEach(EnglishVersion.readable, id: \.self) { version in
                            LabeledContent(version.displayName, value: version.shortName).tag(version)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("English version")
                } footer: {
                    Text("Shown with the Chinese and searched in Search.")
                }
                .listRowBackground(grouped?.row)

                Section {
                    Picker("Layout", selection: setting(\.readingMode)) {
                        Text("Verse").tag(ReadingMode.verse)
                        Text("Paragraph").tag(ReadingMode.paragraph)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                } header: {
                    Text("Layout")
                } footer: {
                    Text(model.settings.readingMode == .verse
                         ? "One verse per line, with English."
                         : "Verses run together as text, in Chinese only.")
                }
                .listRowBackground(grouped?.row)

                if regularWidth {
                    Section {
                        Picker("Verses", selection: setting(\.verseOrder)) {
                            Text("English first").tag(VerseOrder.englishFirst)
                            Text("Chinese first").tag(VerseOrder.chineseFirst)
                        }
                        Picker("Dictionary", selection: setting(\.dictionarySide)) {
                            Text("Left").tag(DictionarySide.left)
                            Text("Right").tag(DictionarySide.right)
                        }
                    } header: {
                        Text("Wide screen")
                    } footer: {
                        Text(columnOrder)
                    }
                    .listRowBackground(grouped?.row)
                }

                Section {
                    NavigationLink(value: SettingsRoute.migration) { MigrationStatusLabel() }
                }
                .listRowBackground(grouped?.row)
            }
            // A new Form per theme: list rows otherwise kept the background they were
            // first drawn with when the theme changed under an open sheet.
            .id(model.settings.theme)
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .accent: AccentPicker()
                case .migration: MigrationStatusView()
                }
            }
            .scrollContentBackground(grouped == nil ? .automatic : .hidden)
            .background { grouped?.background.ignoresSafeArea() }
            .navigationTitle("Reader settings")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel("Close reader settings")
                }
            }
        }
        .presentationDetents([.medium, .large])
        // At regular width a form sheet, centred, rather than a page-wide sheet; the detents apply at compact width.
        .presentationSizing(.form)
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .presentationBackground(grouped.map { AnyShapeStyle($0.background) } ?? AnyShapeStyle(.background))
        .sheetAppearance()
    }

    /// The columns of a wide window from left to right, for side-by-side verses.
    private var columnOrder: String {
        let layout = ReaderLayout(definition: .sidePanel, availableWidth: nil, mode: .verse, showEnglish: true,
                                  textSize: model.settings.textSize, verseOrder: model.settings.verseOrder)
        let names = layout.columns(dictionary: model.settings.dictionarySide).map { column in
            switch column {
            case .chinese: "Chinese"
            case .english: "English"
            case .definition: "dictionary"
            }
        }
        return "From left: \(names.joined(separator: ", "))."
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<ReaderSettings, Value>) -> Binding<Value> {
        model.settingBinding(keyPath)
    }

    private func accentSwatch(_ accent: ReaderAccent) -> Color {
        accent.swatch(theme: model.settings.theme, colors: colors)
    }
}

/// The accent families and a live preview, pushed from the Accent row in Reader settings.
private struct AccentPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        Form {
            Section {
                AccentPreview()
            } footer: {
                Text("Colours the passage title, selected chapters, active controls and the selected word. On light and sepia pages a pastel is shown in a deeper shade so its text stays readable.")
            }
            .listRowBackground(grouped?.row)

            ForEach(ReaderAccent.Family.allCases, id: \.self) { family in
                Section(family.title) {
                    SwatchGrid(options: ReaderAccent.members(of: family), selection: model.settingBinding(\.accent),
                               diameter: 32, rowColor: rowColor(grouped)) { accent in
                        Circle().fill(accent.swatch(theme: model.settings.theme, colors: colors))
                    } label: { $0.title }
                }
                .listRowBackground(grouped?.row)
            }
        }
        .scrollContentBackground(grouped == nil ? .automatic : .hidden)
        .background { grouped?.background.ignoresSafeArea() }
        .navigationTitle("Accent")
        .toolbarTitleDisplayMode(.inline)
    }
}

private extension AppModel {
    func settingBinding<Value>(_ keyPath: WritableKeyPath<ReaderSettings, Value>) -> Binding<Value> {
        Binding { self.settings[keyPath: keyPath] } set: { value in
            self.updateSettings { $0[keyPath: keyPath] = value }
        }
    }
}

private func rowColor(_ grouped: GroupedColors?) -> Color {
    grouped?.row ?? Color(uiColor: .secondarySystemGroupedBackground)
}

struct GroupedColors {
    let background: Color
    let row: Color

    init?(theme: ReadingTheme) {
        guard let palette = theme.palette() else { return nil }
        switch theme {
        case .light: (background, row) = (Color(palette.divider), Color(palette.background))
        case .sepia: (background, row) = (Color(palette.surface), Color(palette.background))
        case .dark: (background, row) = (Color(palette.background), Color(palette.surface))
        default: (background, row) = (Color(palette.background), Color(palette.border))
        }
    }
}

private struct SwatchGrid<Option: Hashable, Swatch: View>: View {
    let options: [Option]
    @Binding var selection: Option
    var diameter: CGFloat = 40
    let rowColor: Color
    @ViewBuilder let swatch: (Option) -> Swatch
    let label: (Option) -> String
    @Environment(\.readerColors) private var colors
    @ScaledMetric(relativeTo: .caption) private var column = 56.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: column), spacing: 4)], spacing: 10) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    VStack(spacing: 5) {
                        swatch(option)
                            .frame(width: diameter, height: diameter)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(colors.border, lineWidth: 0.5))
                            .padding(3)
                            .overlay(Circle().strokeBorder(isSelected ? colors.accent : .clear, lineWidth: 2))
                            .overlay(alignment: .bottomTrailing) {
                                if isSelected { checkmark }
                            }
                        Text(label(option))
                            .font(.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? colors.text : colors.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(option))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }

    private var checkmark: some View {
        Image(systemName: "checkmark")
            .font(.caption2.weight(.heavy))
            .imageScale(.small)
            .foregroundStyle(colors.background)
            .frame(width: 16, height: 16)
            .background(colors.accent, in: Circle())
            .padding(1.5)
            .background(rowColor, in: Circle())
            .offset(x: 2, y: 2)
            .accessibilityHidden(true)
    }
}

private struct AccentPreview: View {
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .body) private var titleSize = 17.0
    @ScaledMetric(relativeTo: .body) private var verseSize = 20.0
    @ScaledMetric(relativeTo: .body) private var chip = 36.0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { title; chapter; Spacer(minLength: 0); verse }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) { title; chapter }
                verse
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(colors.border, lineWidth: 0.5))
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: the passage title, a selected chapter and a selected word in the accent")
    }

    private var title: some View {
        Text("约翰福音").font(typeface.font(size: titleSize)).fontWeight(.semibold)
            .foregroundStyle(colors.accent)
            .fixedSize()
    }

    private var chapter: some View {
        Text("3")
            .font(.callout.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(colors.accent)
            .frame(width: chip, height: chip)
            .background(colors.accentWash, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(colors.accent.opacity(0.5), lineWidth: 1))
    }

    private var verse: some View {
        HStack(spacing: 0) {
            Text("神")
            Text("爱")
                .padding(.horizontal, 2)
                .padding(.vertical, 1)
                .background(colors.accentWash, in: RoundedRectangle(cornerRadius: 5))
                .overlay(alignment: .bottom) {
                    Capsule().fill(colors.accent.opacity(0.5)).frame(height: 1.5).padding(.horizontal, 2)
                }
            Text("世人")
        }
        .font(typeface.font(size: verseSize))
        .foregroundStyle(colors.text)
        .fixedSize()
    }
}

private struct ThemeSwatch: View {
    let theme: ReadingTheme

    var body: some View {
        let glyph = Text("文").font(ReaderTypeface(font: .sans).font(size: 17)).fontWeight(.semibold)
        if let palette = theme.palette() {
            ZStack {
                Color(palette.background)
                glyph.foregroundStyle(Color(palette.text))
            }
        } else {
            let light = ReadingTheme.light.palette()!, dark = ReadingTheme.dark.palette()!
            ZStack {
                HStack(spacing: 0) { Color(light.background); Color(dark.background) }
                glyph.foregroundStyle(Color(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255))
            }
        }
    }
}

struct SizeStepper: View {
    let title: String
    @Binding var size: TextSize

    var body: some View {
        Stepper(value: Binding { size.points } set: { size = TextSize($0) },
                in: TextSize.range, step: TextSize.step) {
            LabeledContent(title) {
                Text("\(Int(size.points)) pt").monospacedDigit()
            }
        }
        .accessibilityLabel("\(title) text size")
        .accessibilityValue("\(Int(size.points)) points")
    }
}

private struct FontOption: View {
    let font: ReaderFont
    @Environment(\.readerTypeface) private var typeface

    var body: some View {
        let face = ReaderTypeface(font: font, bold: typeface.bold)
        LabeledContent {
            Text("神爱世人").font(face.font(size: 20)).accessibilityHidden(true)
        } label: {
            Text(font.title)
        }
    }
}

struct ToneSamples: View {
    let dark: Bool

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(["mā", "má", "mǎ", "mà", "ma"].enumerated()), id: \.offset) { index, sample in
                Text(sample).fontWeight(.semibold).foregroundStyle(Color(ToneColors.color(tone: index + 1, onDarkPage: dark)!))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Tone 1 red, 2 yellow, 3 green, 4 blue, neutral grey")
    }
}

private extension ReadingTheme {
    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .sepia: "Sepia"
        case .dark: "Dark"
        case .black: "Black"
        }
    }
}

private extension ReaderAccent {
    var title: String { rawValue.capitalized }

    /// The swatch shade on the current page. System follows the device appearance.
    func swatch(theme: ReadingTheme, colors: ReaderColors) -> Color {
        let page = theme == .system ? (colors.isDark ? ReadingTheme.dark : .light) : theme
        return page.accentShades(self).map { Color($0.swatch) } ?? colors.accent
    }
}

private extension ReaderAccent.Family {
    var title: String {
        switch self {
        case .classic: "Classic"
        case .standard: "Standard"
        case .pastel: "Pastel"
        }
    }
}
