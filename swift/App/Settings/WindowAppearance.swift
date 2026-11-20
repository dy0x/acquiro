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
