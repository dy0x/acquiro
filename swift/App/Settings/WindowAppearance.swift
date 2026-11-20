import SettingsKit
import SwiftUI
import UIKit

extension View {
    /// Pins the window's light or dark style to the reading theme, so sheets, alerts and
    /// menus match the page. `preferredColorScheme` sets the first frame; setting the
    /// window as well makes the return to System reliable, which SwiftUI has not always
    /// done for presented sheets when the preferred scheme goes back to nil.
    func windowAppearance(_ theme: ReadingTheme) -> some View {
        preferredColorScheme(theme.colorScheme)
            .background(WindowStyle(style: theme.interfaceStyle).allowsHitTesting(false))
    }
}

extension View {
    /// Keeps a sheet's light or dark style on the current reading theme while it is open.
    /// A presented sheet keeps the scheme it was presented with, so without this a theme
    /// change leaves its system parts (title, headers, rows, close button) in the old
    /// scheme while the reader colours behind it update. Apply to the sheet's content.
    func sheetAppearance() -> some View { modifier(SheetAppearance()) }
}

private struct SheetAppearance: ViewModifier {
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerColors) private var colors

    func body(content: Content) -> some View {
        // `colors` was resolved above the sheet against the app's live scheme, so it also
        // gives the right answer for System when the device switches.
        content
            .environment(\.colorScheme, colors.isDark ? .dark : .light)
            .preferredColorScheme(settings.theme.colorScheme)
    }
}

private extension ReadingTheme {
    var interfaceStyle: UIUserInterfaceStyle {
        switch colorScheme {
        case .light: .light
        case .dark: .dark
        default: .unspecified
        }
    }
}

private struct WindowStyle: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> StyleView { StyleView() }
    func updateUIView(_ view: StyleView, context: Context) { view.style = style }

    final class StyleView: UIView {
        var style = UIUserInterfaceStyle.unspecified { didSet { apply() } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }
        private func apply() {
            if let window, window.overrideUserInterfaceStyle != style { window.overrideUserInterfaceStyle = style }
        }
    }
}
