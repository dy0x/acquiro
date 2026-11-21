import SettingsKit
import SwiftUI

extension View {
    /// The reader settings button for a screen's toolbar, and the sheet it opens.
    func readerSettingsButton() -> some View { modifier(ReaderSettingsButton()) }
}

private struct ReaderSettingsButton: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.lookup.dismiss { isPresented = true } } label: {
                        Label("Reader settings", systemImage: "slider.horizontal.3")
                            // A dot while the import from the old app needs a look.
                            .overlay(alignment: .topTrailing) {
                                if model.showsMigrationBadge {
                                    Circle().fill(colors.accent).frame(width: 8, height: 8).offset(x: 3, y: -3)
                                }
                            }
                    }
                    .accessibilityLabel(model.showsMigrationBadge ? "Reader settings, needs attention" : "Reader settings")
                }
            }
            .sheet(isPresented: $isPresented) { ReaderSettingsSheet() }
            // The reader stays live under this sheet; word taps wait until it closes.
            .onChange(of: isPresented) { _, presented in model.lookup.suspended = presented }
    }
}

/// Screens pushed inside the reader settings sheet.
enum SettingsRoute: Hashable {
    case migration
}

/// Theme, accent, text size, font and reading aids. Every change applies to the reader
/// behind the sheet at once and is saved through SettingsKit. At the medium detent the
/// reader stays scrollable, so a size or font can be judged on real text.
struct ReaderSettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        NavigationStack {
            Form {
                Section("Appearance") {
                    SwatchGrid(options: ReadingTheme.allCases, selection: setting(\.theme), rowColor: rowColor(grouped)) { theme in
                        ThemeSwatch(theme: theme)
                    } label: { $0.title }
                }
                .listRowBackground(grouped?.row)

                Section {
                    AccentPreview()
                    ForEach(ReaderAccent.Family.allCases, id: \.self) { family in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(family.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.muted)
                                .accessibilityAddTraits(.isHeader)
                            SwatchGrid(options: ReaderAccent.members(of: family), selection: setting(\.accent),
                                       diameter: 32, rowColor: rowColor(grouped)) { accent in
                                Circle().fill(accentSwatch(accent))
                            } label: { $0.title }
                        }
                    }
                } header: {
                    Text("Accent")
                } footer: {
                    Text("Colours the passage title, selected chapters, active controls and the selected word. On light and sepia pages a pastel is shown in a deeper shade so its text stays readable.")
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
                    Picker("English version", selection: Binding { model.englishVersion } set: { model.chooseEnglish($0) }) {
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

                Section("Reading aids") {
                    // The paragraph layout has no English; the switch keeps its value for verses.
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

                Section {
                    NavigationLink(value: SettingsRoute.migration) { MigrationStatusLabel() }
                }
                .listRowBackground(grouped?.row)
            }
            // A new Form per theme: list rows otherwise kept the background they were
            // first drawn with when the theme changed under an open sheet.
            .id(model.settings.theme)
            // Outside the Form's identity, so a theme change does not pop the pushed screen.
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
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
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .presentationBackground(grouped.map { AnyShapeStyle($0.background) } ?? AnyShapeStyle(.background))
        .sheetAppearance()
    }

    private func setting<Value>(_ keyPath: WritableKeyPath<ReaderSettings, Value>) -> Binding<Value> {
        Binding { model.settings[keyPath: keyPath] } set: { value in
            model.updateSettings { $0[keyPath: keyPath] = value }
        }
    }

    /// An accent's picker chip as it appears on the current page; see `AccentShades`.
    private func accentSwatch(_ accent: ReaderAccent) -> Color {
        let theme = model.settings.theme == .system ? (colors.isDark ? ReadingTheme.dark : .light) : model.settings.theme
        return theme.accentShades(accent).map { Color($0.swatch) } ?? colors.accent
    }

    private func rowColor(_ grouped: GroupedColors?) -> Color {
        grouped?.row ?? Color(uiColor: .secondarySystemGroupedBackground)
    }
}

/// The sheet's grouped-list colours for the fixed themes, so a Sepia or Black reader
/// does not open a grey system sheet. System keeps the stock grouped look. Screens pushed
/// inside the sheet and the More tab's lists use it too.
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

/// Round swatches with names beneath. A custom control because a stock picker cannot show
/// what each page looks like; it wraps to more rows at large text sizes. The choice is
/// marked by a ring, a checkmark badge and a bold name, never by colour alone.
private struct SwatchGrid<Option: Hashable, Swatch: View>: View {
    let options: [Option]
    @Binding var selection: Option
    var diameter: CGFloat = 40
    /// The list row's colour, so the checkmark badge is cut out of the swatch cleanly.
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

    /// The page colour on the accent, which the accent rule keeps at 4.5:1 or more.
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

/// The accent as the reader paints it, on the page colour: the passage title, a selected
/// chapter chip, and a selected word with its wash and underline. It reads the same
/// `ReaderColors` the reader does, so it changes with the theme and the accent at once.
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

    /// 神爱世人 with 爱 marked as the reader marks a selected word.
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

/// The page colour with 文 in its text colour; System shows light and dark halves.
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
                // A mid grey reads on both halves, as in the Flutter swatch.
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

/// A font choice named in its own face, with a short line of scripture as a sample.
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

/// mā má mǎ mà ma in the tone colours, matching the Flutter settings sheet.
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
    /// Flutter's five keep their names; the rest are plain colour names.
    var title: String { rawValue.capitalized }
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
