import SettingsKit
import SwiftUI
import UIKit

/// The reader font resolved for drawing: the chosen family, in bold when Bold Text is on.
/// Bundled faces do not follow Bold Text by themselves, so the bold file is picked here.
struct ReaderTypeface: Equatable {
    var font: ReaderFont = .system
    var bold = false

    /// The face for Chinese text. PingFang SC fills in any character the face lacks, and
    /// under the system font it makes shared Han code points take simplified forms
    /// whatever the device language.
    func uiFont(size: CGFloat) -> UIFont {
        let base = font.postScriptName(bold: bold).flatMap { UIFont(name: $0, size: size) }
            ?? .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        let fallback = UIFontDescriptor(name: bold ? "PingFangSC-Semibold" : "PingFangSC-Regular", size: size)
        return UIFont(descriptor: base.fontDescriptor.addingAttributes([.cascadeList: [fallback]]), size: size)
    }

    func font(size: CGFloat) -> Font { Font(uiFont(size: size) as CTFont) }
}

extension ReaderFont {
    var title: String {
        switch self {
        case .system: "System"
        case .sans: "Noto Sans"
        case .serif: "Noto Serif"
        }
    }
}

extension EnvironmentValues {
    @Entry var readerTypeface = ReaderTypeface()
}
