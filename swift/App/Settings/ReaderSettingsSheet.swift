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
                    SwatchGrid(options: ReadingTheme.allCases, selection: setting(\.theme)) { theme in
                        ThemeSwatch(theme: theme)
                    } label: { $0.title }
                }
                .listRowBackground(grouped?.row)

                Section {
                    SwatchGrid(options: ReaderAccent.allCases, selection: setting(\.accent)) { accent in
                        Circle().fill(accentColor(accent))
                    } label: { $0.title }
                } header: {
                    Text("Accent")
                } footer: {
                    Text("Colours the passage title, selected chapters and active controls.")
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

                Section("Reading aids") {
                    Toggle(isOn: setting(\.showEnglish)) {
                        Text("Show English")
                        Text("Under every verse. When off, tap a verse to see its English.")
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

    /// An accent as it appears on the current page: deeper on light and sepia, lighter on dark.
    private func accentColor(_ accent: ReaderAccent) -> Color {
        let theme = model.settings.theme == .system ? (colors.isDark ? ReadingTheme.dark : .light) : model.settings.theme
        return theme.palette(accent: accent).map { Color($0.accent) } ?? colors.accent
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

/// A row of round swatches with names beneath. A custom control because a stock picker
/// cannot show what each page looks like; it wraps to more rows at large text sizes.
private struct SwatchGrid<Option: Hashable, Swatch: View>: View {
    let options: [Option]
    @Binding var selection: Option
    @ViewBuilder let swatch: (Option) -> Swatch
    let label: (Option) -> String
    @Environment(\.readerColors) private var colors
    @ScaledMetric(relativeTo: .caption) private var column = 56.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: column), spacing: 4)], spacing: 12) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    VStack(spacing: 6) {
                        swatch(option)
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(colors.border, lineWidth: 0.5))
                            .padding(3)
                            .overlay(Circle().strokeBorder(isSelected ? colors.accent : .clear, lineWidth: 2))
                        Text(label(option))
                            .font(.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? colors.text : colors.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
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

private struct SizeStepper: View {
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
private struct ToneSamples: View {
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
}
