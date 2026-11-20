import CoreGraphics

/// Where the reader's hold-a-word card goes: Flutter's `WordDefinitionOverlay` placement.
///
/// The card is at most 320 by 220 points, never wider than the area minus 12-point side
/// margins or taller than it minus 8-point top and bottom margins. It is centred on the
/// touch and clamped inside the area, 16 points above the finger when it fits there,
/// otherwise 16 points below. When it fits on neither side, it goes on the roomier side
/// and is made shorter to fit, down to `minimumHeight`, so it covers the finger only when
/// even that cannot fit (Flutter always kept 220 points and slid over the finger).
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
        if roomAbove >= height {
            isAbove = true
        } else if roomBelow >= height {
            isAbove = false
        } else {
            isAbove = roomAbove >= roomBelow
            height = min(height, max(Self.minimumHeight, isAbove ? roomAbove : roomBelow))
        }

        let x = Self.clamp(touch.x - width / 2, left, max(left, right - width))
        let y = Self.clamp(isAbove ? touch.y - Self.gap - height : touch.y + Self.gap, top, max(top, bottom - height))
        frame = CGRect(x: x, y: y, width: width, height: height)
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}
