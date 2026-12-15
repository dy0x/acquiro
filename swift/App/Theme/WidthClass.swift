import SettingsKit
import SwiftUI

extension WidthClass {
    /// The window's size class, never the device. No size class is compact width.
    init(_ sizeClass: UserInterfaceSizeClass?) {
        self = sizeClass == .regular ? .regular : .compact
    }
}
