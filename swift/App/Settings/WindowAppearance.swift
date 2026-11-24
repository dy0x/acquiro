import SettingsKit
import SwiftUI
import UIKit

extension View {
    /// `preferredColorScheme` sets the first frame; setting the window as well makes the return
    /// to System reliable, which SwiftUI has not always done for presented sheets when the preferred scheme goes back to nil.
    func windowAppearance(_ theme: ReadingTheme) -> some View {
        preferredColorScheme(theme.colorScheme)
            .background(WindowStyle(style: theme.interfaceStyle).allowsHitTesting(false))
    }
}

extension View {
    /// A presented sheet keeps the scheme it was presented with, so without this a theme
    /// change leaves its system parts (title, headers, rows, close button) in the old
    /// scheme while the reader colours behind it update.
    func sheetAppearance() -> some View { modifier(SheetAppearance()) }
}

private struct SheetAppearance: ViewModifier {
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerColors) private var colors

    func body(content: Content) -> some View {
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
