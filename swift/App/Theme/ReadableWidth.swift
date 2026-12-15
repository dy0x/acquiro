import SwiftUI

/// Readable width for screens other than the reader, at regular width only (issue 128).
/// Compact width, which includes the iPhone and a narrow Split View window, is left exactly as it was.
/// Layout follows the size class, never the device.
enum ReadableWidth {
    /// The width of UIKit's readable content guide at the default text size.
    static let maximum: CGFloat = 672
}

extension View {
    /// Insets a list, form or scroll view's content so it is no wider than `ReadableWidth.maximum`,
    /// while the scroll view, its background and its scroll indicator still fill the window.
    /// Apply it to the scroll view itself, inside any `.sheet`, so a presented sheet does not inherit the margins.
    func readableContentMargins() -> some View { modifier(ReadableContentMargins()) }

    /// Caps content that is not in a scroll view, such as Listen's controls, at `ReadableWidth.maximum`, centred.
    func readableWidth() -> some View { modifier(ReadableFrame()) }
}

private struct ReadableContentMargins: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// Nil keeps the platform's own margin, which is used whenever the window is narrow enough not to need more.
    private var margin: CGFloat? {
        guard sizeClass == .regular else { return nil }
        let side = (width - ReadableWidth.maximum) / 2
        return side > 20 ? side : nil
    }
}

private struct ReadableFrame: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: sizeClass == .regular ? ReadableWidth.maximum : .infinity)
            .frame(maxWidth: .infinity)
    }
}
