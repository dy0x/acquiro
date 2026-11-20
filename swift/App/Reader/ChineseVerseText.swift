import SwiftUI
import UIKit

/// Chinese verse text drawn by a TextKit 2 text view rather than SwiftUI `Text`.
///
/// Chosen so tap-to-lookup can map a touch to a character: `ChineseTextView.characterIndex(at:)`
/// returns the UTF-16 offset under a point, which a segmenter can turn into a word.
/// SwiftUI `Text` exposes no character positions. The view is non-interactive for now, so
/// taps reach the verse row; the lookup slice turns interaction on and adds the gesture.
struct ChineseVerseText: UIViewRepresentable {
    let text: String
    let pointSize: CGFloat
    let lineHeight: CGFloat
    let color: UIColor

    func makeUIView(context: Context) -> ChineseTextView { ChineseTextView() }

    func updateUIView(_ view: ChineseTextView, context: Context) {
        let attributed = ChineseTextView.attributed(text, pointSize: pointSize, lineHeight: lineHeight, color: color)
        if view.attributedText != attributed { view.attributedText = attributed }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ChineseTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fitted.height))
    }
}

final class ChineseTextView: UITextView {
    init() {
        super.init(frame: .zero, textContainer: nil)
        isEditable = false
        isSelectable = false
        isScrollEnabled = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The UTF-16 offset of the character under `point`, in this view's coordinates.
    func characterIndex(at point: CGPoint) -> Int? {
        guard let range = characterRange(at: point) else { return nil }
        return offset(from: beginningOfDocument, to: range.start)
    }

    /// System font, falling back to PingFang SC so shared Han code points take simplified
    /// glyph forms whatever the device language. Each line is `lineHeight` tall with the
    /// glyphs centred, like Flutter's `height: 1.9`.
    static func attributed(_ text: String, pointSize: CGFloat, lineHeight: CGFloat, color: UIColor) -> NSAttributedString {
        let descriptor = UIFont.systemFont(ofSize: pointSize).fontDescriptor
            .addingAttributes([.cascadeList: [UIFontDescriptor(name: "PingFangSC-Regular", size: pointSize)]])
        let font = UIFont(descriptor: descriptor, size: pointSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        paragraph.lineBreakStrategy = .standard
        return NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
            .baselineOffset: (lineHeight - font.lineHeight) / 4,
            .kern: 0.1,
        ])
    }
}
