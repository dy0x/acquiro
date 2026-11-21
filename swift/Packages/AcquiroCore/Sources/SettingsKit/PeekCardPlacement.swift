import CoreGraphics

/// Where the reader's hold-a-word card goes: Flutter's `WordDefinitionOverlay` placement.
///
/// The card is at most 320 by 220 points, never wider than the area minus 12-point side
/// margins or taller than it minus 8-point top and bottom margins. It is centred on the
/// touch and clamped inside the area, 16 points above the finger, made shorter to fit down
/// to `minimumHeight`. Only when not even that fits above does it go 16 points below, where
/// the thumb covers part of it, shortened the same way. It covers the finger only when
/// neither side fits `minimumHeight`. Flutter kept 220 points and went below whenever the
/// full card did not fit above, under the thumb for any word near the top of the page.
public struct PeekCardPlacement: Equatable, Sendable {
    public static let maximumSize = CGSize(width: 320, height: 220)
    public static let sideMargin: CGFloat = 12
    public static let verticalMargin: CGFloat = 8
    public static let gap: CGFloat = 16
    public static let minimumHeight: CGFloat = 96

    /// The space the card may take. It is laid out at the frame's bottom edge when above
    /// the finger and at its top edge when below, and may be shorter than the frame.
    public let frame: CGRect
    /// Whether the card sits above the finger; it grows away from the finger either way.
    public let isAbove: Bool

    /// `touch` and `area` share one coordinate space; `area` is the safe area to stay in.
    public init(touch: CGPoint, in area: CGRect) {
        let left = area.minX + Self.sideMargin
        let right = area.maxX - Self.sideMargin
        let top = area.minY + Self.verticalMargin
        let bottom = area.maxY - Self.verticalMargin
        let width = min(Self.maximumSize.width, max(0, right - left))
        var height = min(Self.maximumSize.height, max(0, bottom - top))

        let roomAbove = touch.y - Self.gap - top
        let roomBelow = bottom - (touch.y + Self.gap)
        // Above whenever a card of `minimumHeight` fits there: the hand comes from below,
        // so a card under the finger sits under the thumb.
        isAbove = roomAbove >= Self.minimumHeight || roomAbove >= roomBelow
        height = min(height, max(Self.minimumHeight, isAbove ? roomAbove : roomBelow))

        let x = Self.clamp(touch.x - width / 2, left, max(left, right - width))
        let y = Self.clamp(isAbove ? touch.y - Self.gap - height : touch.y + Self.gap, top, max(top, bottom - height))
        frame = CGRect(x: x, y: y, width: width, height: height)
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}
