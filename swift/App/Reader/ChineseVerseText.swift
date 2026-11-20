import DictionaryKit
import SettingsKit
import SwiftUI
import UIKit

/// Chinese verse text drawn with TextKit 1 in a plain view rather than SwiftUI `Text`.
///
/// Word lookup needs character geometry: which character is under a tap, the boxes of the
/// selected word for its highlight, and each character's box so its pinyin can sit above it.
/// SwiftUI `Text` exposes none of that. The view owns its line layout (see
/// `ChineseLineLayout`) so the glyph position within each line is known, not inferred.
struct ChineseVerseText: UIViewRepresentable {
    let text: String
    let pointSize: CGFloat
    let lineHeight: CGFloat
    let color: UIColor
    var typeface = ReaderTypeface()
    var decoration = ChineseTextDecoration()
    /// Gives the row a handle on the view for hit-testing taps.
    var probe: ChineseTextProbe?

    func makeUIView(context: Context) -> ChineseTextView { ChineseTextView() }

    func updateUIView(_ view: ChineseTextView, context: Context) {
        probe?.view = view
        let attributed = ChineseTextView.attributed(text, pointSize: pointSize, lineHeight: lineHeight, color: color, typeface: typeface)
        view.update(attributed, pointSize: pointSize, lineHeight: lineHeight, decoration: decoration)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ChineseTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: uiView.height(forWidth: width))
    }
}

/// What is drawn on top of the plain verse: pinyin, tone colours and the selected word.
struct ChineseTextDecoration: Equatable {
    /// Per-character readings; drawn above the text when `showPinyin` is on.
    var pinyin: [PinyinAnnotation] = []
    var showPinyin = false
    var toneColors = false
    var darkPage = false
    var pinyinColor: UIColor = .secondaryLabel
    /// The selected word's UTF-16 range, painted with an accent wash and underline.
    var highlight: Range<Int>?
    var accent: UIColor = .tintColor
    /// Search matches as UTF-16 ranges, painted behind the characters.
    var searchMatches: [Range<Int>] = []
    var searchColor: UIColor = .clear
}

@MainActor final class ChineseTextProbe {
    weak var view: ChineseTextView?
}

final class ChineseTextView: UIView {
    private let storage = NSTextStorage()
    private let layoutManager = NSLayoutManager()
    private let container = NSTextContainer(size: .zero)
    private let lines = ChineseLineLayout()
    private var decoration = ChineseTextDecoration()
    private var pointSize: CGFloat = 17
    private var source: NSAttributedString?

    init() {
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
        container.lineFragmentPadding = 0
        layoutManager.delegate = lines
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(_ attributed: NSAttributedString, pointSize: CGFloat, lineHeight: CGFloat, decoration: ChineseTextDecoration) {
        guard attributed != source || decoration != self.decoration || lineHeight != lines.lineHeight else { return }
        let relayout = attributed != source || lineHeight != lines.lineHeight || decoration.toneColors != self.decoration.toneColors
            || (decoration.toneColors && (decoration.pinyin != self.decoration.pinyin || decoration.darkPage != self.decoration.darkPage))
        source = attributed
        self.decoration = decoration
        self.pointSize = pointSize
        if relayout {
            let font = attributed.length > 0 ? attributed.attribute(.font, at: 0, effectiveRange: nil) as? UIFont : nil
            lines.configure(lineHeight: lineHeight, font: font ?? .systemFont(ofSize: pointSize))
            let text = NSMutableAttributedString(attributedString: attributed)
            if decoration.toneColors {
                for annotation in decoration.pinyin where annotation.range.upperBound <= text.length {
                    if let color = toneColor(annotation.syllable.tone) {
                        text.addAttribute(.foregroundColor, value: color, range: NSRange(annotation.range))
                    }
                }
            }
            storage.setAttributedString(text)
            invalidateIntrinsicContentSize()
        }
        setNeedsDisplay()
    }

    func height(forWidth width: CGFloat) -> CGFloat {
        container.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        return ceil(layoutManager.usedRect(for: container).height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if container.size.width != bounds.width {
            container.size = CGSize(width: bounds.width, height: .greatestFiniteMagnitude)
            setNeedsDisplay()
        }
    }

    // MARK: Hit-testing

    /// The word under `point`, following Flutter's `hitTestTextToken`: a word is hit when the
    /// point falls within 3 pt of its line boxes; where boxes overlap, the word holding the
    /// nearest caret position wins. Punctuation outside a word's boxes hits nothing.
    func wordIndex(at point: CGPoint, in words: [Range<Int>]) -> Int? {
        let caret = caretOffset(at: point)
        let candidates = words.indices.filter { index in
            !words[index].isEmpty && boxes(for: words[index]).contains { $0.insetBy(dx: -3, dy: -3).contains(point) }
        }
        return candidates.first { words[$0].lowerBound <= caret && caret <= words[$0].upperBound } ?? candidates.first
    }

    /// The UTF-16 offset of the character whose box holds `point`, for taps that come before
    /// the verse has been segmented.
    func characterIndex(at point: CGPoint) -> Int? {
        guard storage.length > 0 else { return nil }
        let index = layoutManager.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil)
        guard index < storage.length else { return nil }
        let range = (storage.string as NSString).rangeOfComposedCharacterSequence(at: index)
        return boxes(for: range.location..<NSMaxRange(range)).contains { $0.insetBy(dx: -3, dy: -3).contains(point) } ? range.location : nil
    }

    private func caretOffset(at point: CGPoint) -> Int {
        guard storage.length > 0 else { return 0 }
        var fraction: CGFloat = 0
        let index = layoutManager.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: &fraction)
        return index + (fraction > 0.5 ? 1 : 0)
    }

    /// One rectangle per line the range covers, each the full height of its line.
    private func boxes(for range: Range<Int>) -> [CGRect] {
        guard range.upperBound <= storage.length, !range.isEmpty else { return [] }
        let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(range), actualCharacterRange: nil)
        var result: [CGRect] = []
        layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { rect, _ in
            result.append(rect)
        }
        return result
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard storage.length > 0 else { return }
        layoutManager.ensureLayout(for: container)
        let pinyinFont = UIFont.systemFont(ofSize: pointSize * 0.45)
        let labelHeight = ceil(pinyinFont.lineHeight)
        drawSearchMatches()
        if let highlight = decoration.highlight {
            drawHighlight(highlight, labelHeight: labelHeight)
        }
        let glyphs = layoutManager.glyphRange(for: container)
        layoutManager.drawGlyphs(forGlyphRange: glyphs, at: .zero)
        if decoration.showPinyin {
            drawPinyin(font: pinyinFont, labelHeight: labelHeight)
        }
    }

    /// A flat wash behind each search match, the height of the characters, as Flutter's
    /// span background. It sits under the selected word's mark, so both stay visible.
    private func drawSearchMatches() {
        guard !decoration.searchMatches.isEmpty else { return }
        decoration.searchColor.setFill()
        for range in decoration.searchMatches {
            for box in boxes(for: range) {
                let glyph = lines.glyphBand(in: box)
                UIBezierPath(roundedRect: glyph.insetBy(dx: -1, dy: -1), cornerRadius: 3).fill()
            }
        }
    }

    /// An accent wash behind the word, reaching up over its pinyin, with a thin accent rule
    /// under the characters: the reader's selection mark, never a solid pill.
    private func drawHighlight(_ range: Range<Int>, labelHeight: CGFloat) {
        let wash = decoration.accent.withAlphaComponent(decoration.darkPage ? 0.22 : 0.12)
        let line = decoration.accent.withAlphaComponent(0.5)
        for box in boxes(for: range) {
            let glyph = lines.glyphBand(in: box)
            let top = decoration.showPinyin ? glyph.minY - labelHeight - 4 : glyph.minY - 3
            let washRect = CGRect(x: box.minX - 2, y: top, width: box.width + 4, height: glyph.maxY + 4 - top)
            wash.setFill()
            UIBezierPath(roundedRect: washRect, cornerRadius: 5).fill()
            line.setFill()
            UIBezierPath(roundedRect: CGRect(x: box.minX, y: glyph.maxY + 2, width: box.width, height: 1.5), cornerRadius: 0.75).fill()
        }
    }

    /// Each reading centred over its character just above the glyphs, squeezed sideways when
    /// it is wider than the character, as in Flutter's `ChinesePinyinText`.
    private func drawPinyin(font: UIFont, labelHeight: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        for annotation in decoration.pinyin {
            guard let box = boxes(for: annotation.range).first else { continue }
            let color = decoration.toneColors ? toneColor(annotation.syllable.tone) ?? decoration.pinyinColor : decoration.pinyinColor
            let label = NSAttributedString(string: annotation.syllable.text, attributes: [.font: font, .foregroundColor: color])
            let width = label.size().width
            guard width > 0 else { continue }
            let scale = min(1, box.width / width)
            let glyph = lines.glyphBand(in: box)
            let top = max(box.minY, glyph.minY - labelHeight - 2)
            context.saveGState()
            context.translateBy(x: box.midX - width * scale / 2, y: top)
            context.scaleBy(x: scale, y: 1)
            label.draw(at: .zero)
            context.restoreGState()
        }
    }

    private func toneColor(_ tone: Int) -> UIColor? {
        ToneColors.color(tone: tone, onDarkPage: decoration.darkPage).map(UIColor.init)
    }

    /// The reader font (see `ReaderTypeface` for the PingFang SC fallback). Line height and
    /// glyph placement come from `ChineseLineLayout`, which centres the glyphs in each line
    /// like Flutter's `height`.
    static func attributed(_ text: String, pointSize: CGFloat, lineHeight: CGFloat, color: UIColor,
                           typeface: ReaderTypeface = ReaderTypeface()) -> NSAttributedString {
        let font = typeface.uiFont(size: pointSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        paragraph.lineBreakStrategy = .standard
        return NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
            .kern: 0.1,
        ])
    }
}

/// Fixes every line to `lineHeight` with the glyphs centred vertically, so pinyin can be
/// placed in the space above them. Layout runs on the main thread with the view.
final class ChineseLineLayout: NSObject, NSLayoutManagerDelegate {
    private(set) var lineHeight: CGFloat = 0
    private var ascender: CGFloat = 0
    private var descender: CGFloat = 0

    func configure(lineHeight: CGFloat, font: UIFont) {
        self.lineHeight = lineHeight
        ascender = font.ascender
        descender = font.descender
    }

    /// Distance from the top of a line to its baseline.
    private var baseline: CGFloat { (lineHeight - (ascender - descender)) / 2 + ascender }

    /// The vertical extent of the glyphs within a line box.
    func glyphBand(in line: CGRect) -> CGRect {
        CGRect(x: line.minX, y: line.minY + baseline - ascender, width: line.width, height: ascender - descender)
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<CGRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<CGRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        guard lineHeight > 0 else { return false }
        lineFragmentRect.pointee.size.height = lineHeight
        lineFragmentUsedRect.pointee.size.height = lineHeight
        baselineOffset.pointee = baseline
        return true
    }
}
