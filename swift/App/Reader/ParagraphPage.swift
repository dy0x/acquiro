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
                            .id(block.id)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // A tap beside the text closes an open definition, as in the verse layout.
                .onTapGesture { model.lookup.dismissIfPresented() }
            }
            .environment(\.lookupChapter, chinese)
            .contentMargins(.bottom, model.lookup.isPresented ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
            }
            .onScrollTargetVisibilityChange(idType: ClosedRange<Int>.self, threshold: 0.001) { ids in
                // The top block's verses, kept for a switch to the verse layout.
                guard let top = ids.min(by: { $0.lowerBound < $1.lowerBound }),
                      let block = blocks.first(where: { $0.id == top }) else { return }
                model.readerScrolled(toRow: block.verses.map(\.reference))
            }
            .onChange(of: model.lookup.reveal) { _, request in
                guard let request, request.verse.chapter == chinese.reference,
                      let id = ParagraphLayout.block(holding: request.verse, in: blocks)?.id else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .task(id: model.focusVerse) {
                guard let focus = model.focusVerse, focus.chapter == chinese.reference else { return }
                if let id = ParagraphLayout.block(holding: focus, in: blocks)?.id { proxy.scrollTo(id, anchor: .top) }
                model.focusVerse = nil
            }
        }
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
