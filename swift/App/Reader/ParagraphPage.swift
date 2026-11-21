import BibleKit
import SettingsKit
import SwiftUI

/// One chapter in the paragraph layout: the Chinese verses run together, each with its
/// number inline, cut into blocks at sentence ends (see `ParagraphLayout`). Chinese only,
/// as in Flutter; Show English keeps its value for the verse layout.
struct ParagraphPage: View {
    let chinese: Chapter
    @Environment(AppModel.self) private var model
    @Environment(\.readerSettings) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Each block's frame, keyed by its first verse, for the top block (see `ChapterPage`).
    @State private var frames = VerseFrames()

    private var isCurrent: Bool { model.page == .chapter(chinese.reference) }

    var body: some View {
        let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
        // The same Chinese size and line height as the verse layout.
        let chineseSize = metrics.scaled(settings.textSize.points * 1.1)
        let lineHeight = chineseSize * (settings.showPinyin ? 2.8 : 1.9)
        let blocks = Self.blocks(for: chinese, pointSize: chineseSize, lineHeight: lineHeight)
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: lineHeight * 0.35) {
                    // Named by their verses, so a block cut differently at another text size
                    // is a new view with fresh state.
                    ForEach(blocks) { block in
                        LookupParagraphText(block: block, pointSize: chineseSize, lineHeight: lineHeight)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(VerseFrames.space)) } action: {
                                frames.rows[block.id.lowerBound] = $0
                            }
                            .id(block.id)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .coordinateSpace(.named(VerseFrames.space))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // A tap beside the text closes an open definition, as in the verse layout.
                .onTapGesture { model.lookup.dismissIfPresented() }
            }
            .environment(\.lookupChapter, chinese)
            .contentMargins(.bottom, model.lookup.isPresented ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
                frames.top = new
                reportAnchor(blocks, byUser: true)
            }
            // Blocks cut afresh (text size, pinyin) are new rows; drop the old frames.
            .onChange(of: blocks.map(\.id)) { frames.rows = [:] }
            .onChange(of: isCurrent) { _, current in
                if current { reportAnchor(blocks, byUser: false) }
            }
            .onChange(of: model.lookup.reveal) { _, request in
                guard let request, request.verse.chapter == chinese.reference,
                      let id = ParagraphLayout.block(holding: request.verse, in: blocks)?.id else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            // A restore puts the block holding the verse at the top; a fraction measures a verse
            // row, so it does not apply here.
            .task(id: model.focus) {
                guard let focus = model.focus, focus.verse.chapter == chinese.reference else { return }
                if let id = ParagraphLayout.block(holding: focus.verse, in: blocks)?.id { proxy.scrollTo(id, anchor: .top) }
                if model.focus == focus { model.focus = nil }
            }
        }
    }

    /// Reports the top block's verses as the scroll anchor (`AppModel.readerAnchorChanged(block:byUser:)`).
    /// Only the page on screen reports, and not while a restore is on its way to this chapter.
    private func reportAnchor(_ blocks: [ParagraphBlock], byUser: Bool) {
        guard isCurrent, model.focus?.verse.chapter != chinese.reference,
              let (first, _) = frames.anchor(),
              let block = blocks.first(where: { $0.id.lowerBound == first }) else { return }
        model.readerAnchorChanged(block: block.verses.map(\.reference), byUser: byUser)
    }

    /// Blocks whose text stays under about 4,000 pt tall at this size, so each draws as one
    /// view, estimated for a 320 pt column, narrower than any iPhone's.
    private static func blocks(for chapter: Chapter, pointSize: CGFloat, lineHeight: CGFloat) -> [ParagraphBlock] {
        let lines = max(1, Int(4000 / lineHeight))
        let perLine = max(1, Int(320 / pointSize))
        let limit = min(400, lines * perLine)
        return ParagraphLayout.blocks(for: chapter, target: min(150, limit / 2), limit: limit)
    }
}
