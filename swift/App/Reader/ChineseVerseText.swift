import LookupKit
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
    /// Verse numbers set inside the text, as in the paragraph layout.
    var numbers: [VerseNumberRun] = []
    var decoration = ChineseTextDecoration()
    /// Gives the row a handle on the view for hit-testing taps.
    var probe: ChineseTextProbe?
    /// What holding a word looks up; nil turns holding off.
    var hold: WordHoldTarget?

    func makeUIView(context: Context) -> ChineseTextView { ChineseTextView() }

    func updateUIView(_ view: ChineseTextView, context: Context) {
        probe?.view = view
        view.holdTarget = hold
        let attributed = ChineseTextView.attributed(text, pointSize: pointSize, lineHeight: lineHeight, color: color, typeface: typeface, numbers: numbers)
        view.update(attributed, pointSize: pointSize, lineHeight: lineHeight, decoration: decoration)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ChineseTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: uiView.height(forWidth: width))
    }
}

/// A verse number inside running text: small, raised and coloured like the verse layout's
/// number column, in place of a separate column.
struct VerseNumberRun: Equatable {
    let range: Range<Int>
    let color: UIColor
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
    /// The fill behind the selected word, with its opacity; see `AccentWash`.
    var accentWash: UIColor = .clear
    /// Search matches as UTF-16 ranges, painted behind the characters.
    var searchMatches: [Range<Int>] = []
    var searchColor: UIColor = .clear
}

@MainActor final class ChineseTextProbe {
    weak var view: ChineseTextView?
}

/// Where a hold on a verse's text sends the word under the finger.
struct WordHoldTarget {
    let lookup: LookupModel
    /// The word with a dictionary entry at a point in the view, or nil.
    let word: @MainActor (ChineseTextView, CGPoint) -> WordSelection?
}

final class ChineseTextView: UIView {
    private let storage = NSTextStorage()
    private let layoutManager = NSLayoutManager()
    private let container = NSTextContainer(size: .zero)
    private let lines = ChineseLineLayout()
    private var decoration = ChineseTextDecoration()
    private var pointSize: CGFloat = 17
    private var source: NSAttributedString?
    var holdTarget: WordHoldTarget?
    private lazy var holdRecognizer = HoldRecognizer(target: self, action: #selector(held))
    /// Kept for the view's life and prepared on touch-down, so the first tick is on time.
    private lazy var holdImpact = UIImpactFeedbackGenerator(style: .medium, view: self)
    private lazy var holdTick = UISelectionFeedbackGenerator(view: self)
    /// The word found when the hold asked to begin, so `.began` does not look again.
    private var holdStart: WordSelection?
    /// Each word's line boxes for the current layout, so a finger sliding across the verse
    /// does not enumerate TextKit rects for every word on every move.
    private var wordBoxes: (words: [Range<Int>], width: CGFloat, layout: Int, boxes: [[CGRect]])?
    private var layoutVersion = 0
    /// Verse views on screen, so a hold that began in one verse can slide into the next.
    private static let onScreen = NSHashTable<ChineseTextView>.weakObjects()

    init() {
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        // Taps stay with the row's SwiftUI gesture; the view takes touches only for the
        // hold recogniser below.
        holdRecognizer.minimumPressDuration = 0.35
        holdRecognizer.touchDown = { [unowned self] in
            holdTarget?.lookup.holdTouchDown()
            holdImpact.prepare()
            holdTick.prepare()
        }
        addGestureRecognizer(holdRecognizer)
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
            // The text's font from its last character: paragraph text starts with a verse number.
            let font = attributed.length > 0 ? attributed.attribute(.font, at: attributed.length - 1, effectiveRange: nil) as? UIFont : nil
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
            layoutVersion += 1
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

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            Self.onScreen.add(self)
        } else {
            Self.onScreen.remove(self)
            if holdRecognizer.state == .began || holdRecognizer.state == .changed { holdTarget?.lookup.endHold() }
        }
    }

    // MARK: Hold

    /// A UIKit long press rather than a SwiftUI gesture: it reports the finger's position
    /// on every move and fails by itself once the finger travels 10 pt before 0.35 s, so a
    /// scroll or a chapter swipe starts as before. It begins only on a word with an entry
    /// (see `gestureRecognizerShouldBegin`); a hold anywhere else stays an ordinary touch.
    @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
        guard let lookup = holdTarget?.lookup else { return }
        let location = recognizer.location(in: nil)
        switch recognizer.state {
        case .began:
            guard let word = holdStart else { return }
            holdStart = nil
            stopEnclosingScrolling()
            holdImpact.impactOccurred(at: recognizer.location(in: self))
            // Only the entrance is animated; moving and lifting are immediate.
            _ = withAnimation(.easeOut(duration: 0.18)) { lookup.beginHold(on: word, at: location) }
        case .changed:
            let word = heldWord(atWindowPoint: location)
            let change = lookup.peekWord == nil && word != nil
                ? withAnimation(.easeOut(duration: 0.18)) { lookup.moveHold(to: word, at: location) }
                : lookup.moveHold(to: word, at: location)
            if change == .appeared || change == .changed {
                holdTick.selectionChanged(at: recognizer.location(in: self))
                holdTick.prepare()
            }
        default:
            lookup.endHold()
        }
    }

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === holdRecognizer else { return super.gestureRecognizerShouldBegin(recognizer) }
        guard let lookup = holdTarget?.lookup else { return false }
        let word = heldWord(atWindowPoint: recognizer.location(in: nil))
        guard lookup.canBeginHold(on: word) else { return false }
        holdStart = word
        return true
    }

    /// The word under a window point, in this verse or whichever verse the finger has
    /// slid into.
    private func heldWord(atWindowPoint point: CGPoint) -> WordSelection? {
        if let word = word(in: self, atWindowPoint: point) { return word }
        for view in Self.onScreen.allObjects where view !== self && view.window === window {
            if let word = word(in: view, atWindowPoint: point) { return word }
        }
        return nil
    }

    /// The outer nil means the point is outside `view`; an inner nil means it is inside on
    /// no word. A point inside a view ends the search there, so moves within this verse
    /// never look at the others.
    private func word(in view: ChineseTextView, atWindowPoint point: CGPoint) -> WordSelection?? {
        guard let target = view.holdTarget else { return nil }
        let local = view.convert(point, from: nil)
        guard view.bounds.insetBy(dx: -3, dy: -3).contains(local) else { return nil }
        return .some(target.word(view, local))
    }

    /// Resets each enclosing scroll view's pan so the held finger cannot scroll or page.
    /// A pan that was already off (a scroll view disabled on purpose) is left off.
    private func stopEnclosingScrolling() {
        var ancestor = superview
        while let view = ancestor {
            if let pan = (view as? UIScrollView)?.panGestureRecognizer, pan.isEnabled {
                pan.isEnabled = false
                pan.isEnabled = true
            }
            ancestor = view.superview
        }
    }

    // MARK: Hit-testing

    /// The word under `point`, following Flutter's `hitTestTextToken`: a word is hit when the
    /// point falls within 3 pt of its line boxes; where boxes overlap, the word holding the
    /// nearest caret position wins. Punctuation outside a word's boxes hits nothing.
    func wordIndex(at point: CGPoint, in words: [Range<Int>]) -> Int? {
        let caret = caretOffset(at: point)
        let boxes = boxes(forWords: words)
        let candidates = words.indices.filter { index in
            !words[index].isEmpty && boxes[index].contains { $0.insetBy(dx: -3, dy: -3).contains(point) }
        }
        return candidates.first { words[$0].lowerBound <= caret && caret <= words[$0].upperBound } ?? candidates.first
    }

    /// The UTF-16 offset of the character nearest `point`, wherever it falls, so a tap in
    /// running text can be given to the verse it is in before any word is matched.
    func nearestCharacterIndex(at point: CGPoint) -> Int? {
        guard storage.length > 0 else { return nil }
        return min(layoutManager.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil), storage.length - 1)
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

    /// Every word's boxes, from the cache while the text and the layout width are unchanged.
    private func boxes(forWords words: [Range<Int>]) -> [[CGRect]] {
        let width = container.size.width
        if let cached = wordBoxes, cached.words == words, cached.width == width, cached.layout == layoutVersion {
            return cached.boxes
        }
        let boxes = words.map { boxes(for: $0) }
        wordBoxes = (words, width, layoutVersion, boxes)
        return boxes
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
        let line = decoration.accent.withAlphaComponent(0.5)
        for box in boxes(for: range) {
            let glyph = lines.glyphBand(in: box)
            let top = decoration.showPinyin ? glyph.minY - labelHeight - 4 : glyph.minY - 3
            let washRect = CGRect(x: box.minX - 2, y: top, width: box.width + 4, height: glyph.maxY + 4 - top)
            decoration.accentWash.setFill()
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
                           typeface: ReaderTypeface = ReaderTypeface(), numbers: [VerseNumberRun] = []) -> NSAttributedString {
        let font = typeface.uiFont(size: pointSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        paragraph.lineBreakStrategy = .standard
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
            .kern: 0.1,
        ])
        // Flutter's paragraph numbers are 0.55 of the text size; raised so they read as
        // markers, not as part of the sentence.
        let numberFont = UIFont.monospacedDigitSystemFont(ofSize: pointSize * 0.55, weight: .semibold)
        for number in numbers where number.range.upperBound <= result.length {
            result.addAttributes([.font: numberFont, .foregroundColor: number.color, .baselineOffset: pointSize * 0.3],
                                 range: NSRange(number.range))
        }
        return result
    }
}

/// The hold recogniser, telling the view when a finger first touches it.
private final class HoldRecognizer: UILongPressGestureRecognizer {
    var touchDown: (() -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        touchDown?()
        super.touchesBegan(touches, with: event)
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
