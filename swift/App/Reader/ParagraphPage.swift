import BibleKit
import LibraryKit
import SettingsKit
import SwiftUI

struct ParagraphPage: View {
    let chinese: Chapter
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.readerSettings) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var frames = VerseFrames()

    private var isCurrent: Bool { contexts.page == .chapter(chinese.reference) }

    var body: some View {
        let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
        let chineseSize = metrics.scaled(settings.textSize.points * 1.1)
        let lineHeight = chineseSize * (settings.showPinyin ? 2.8 : 1.9)
        let blocks = Self.blocks(for: chinese, pointSize: chineseSize, lineHeight: lineHeight)
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: lineHeight * 0.35) {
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
                .onTapGesture { model.lookup.dismissIfPresented() }
            }
            .environment(\.lookupChapter, chinese)
            .contentMargins(.bottom, model.lookup.isPresented ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
                frames.top = new
                reportScroll(blocks)
            }
            .onChange(of: blocks.map(\.id)) { frames.rows = [:] }
            .onChange(of: isCurrent) { _, current in
                if current { reportScroll(blocks) }
            }
            .onChange(of: model.lookup.reveal) { _, request in
                guard let request, request.verse.chapter == chinese.reference,
                      let id = ParagraphLayout.block(holding: request.verse, in: blocks)?.id else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .task(id: contexts.target) {
                guard let target = contexts.target, target.verse.chapter == chinese.reference, !Task.isCancelled else { return }
                if let id = ParagraphLayout.block(holding: target.verse, in: blocks)?.id { proxy.scrollTo(id, anchor: .top) }
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled else { return }
                contexts.arrived(at: target)
            }
        }
    }

    private func reportScroll(_ blocks: [ParagraphBlock]) {
        guard let (first, _) = frames.anchor(),
              let block = blocks.first(where: { $0.id.lowerBound == first }) else { return }
        contexts.reportScroll(topRow: block.verses.map(\.reference), fraction: 0)
    }

    private static func blocks(for chapter: Chapter, pointSize: CGFloat, lineHeight: CGFloat) -> [ParagraphBlock] {
        let lines = max(1, Int(4000 / lineHeight))
        let perLine = max(1, Int(320 / pointSize))
        let limit = min(400, lines * perLine)
        return ParagraphLayout.blocks(for: chapter, target: min(150, limit / 2), limit: limit)
    }
}
