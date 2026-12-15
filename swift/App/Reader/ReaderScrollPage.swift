import BibleKit
import LibraryKit
import LookupKit
import SettingsKit
import SwiftUI

/// The scrolling page both reading layouts share. Each row is a verse or a paragraph block;
/// the page reports their frames to `ReadingContexts`, which decides the place, and scrolls to
/// the contexts' target, a word the lookup reveals, and back to a saved offset within a verse.
struct ReaderScrollPage<Item, Row: View>: View {
    let chinese: Chapter
    let items: [Item]
    let verses: (Item) -> [VerseReference]
    var spacing: CGFloat = 0
    var horizontalPadding: CGFloat
    /// The widest the rows may be, centred; nil fills the page, as on the iPhone.
    var columnCap: CGFloat?
    var dismissesLookupOnBackgroundTap = false
    @ViewBuilder let row: (Item) -> Row

    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.definitionPresentation) private var definition
    @State private var frames = RowFrames()
    @State private var marker: ReadingContexts.Target?

    private struct Keyed: Identifiable {
        let id: Int
        let item: Item
        let verses: [VerseReference]
    }

    private var isCurrent: Bool { contexts.page == .chapter(chinese.reference) }

    var body: some View {
        let keyed = items.compactMap { item -> Keyed? in
            let verses = verses(item)
            return verses.first.map { Keyed(id: $0.number, item: item, verses: verses) }
        }
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: spacing) {
                    ForEach(keyed) { entry in
                        row(entry.item)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(RowFrames.space)) } action: {
                                frames.rows[entry.id] = $0
                            }
                            .overlay {
                                if let marker, entry.verses == [marker.verse] { AnchorMarker(fraction: marker.fraction) }
                            }
                            .id(entry.id)
                    }
                }
                .modifier(CenteredColumn(cap: columnCap))
                .padding(.horizontal, horizontalPadding)
                .padding(.top, 8)
                .coordinateSpace(.named(RowFrames.space))
                .modifier(BackgroundTap(enabled: dismissesLookupOnBackgroundTap) { model.lookup.session.dismiss() })
            }
            .environment(\.lookupChapter, chinese)
            .contentMargins(.bottom, sheetCoversPage ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.reader?.scrolled(by: new - old, offset: new)
                frames.top = new
                reportScroll(keyed)
            }
            .onChange(of: keyed.map(\.id)) { frames.rows = [:] }
            .onChange(of: isCurrent) { _, current in
                if current { reportScroll(keyed) }
            }
            .onChange(of: model.lookup.session.reveal) { _, request in
                guard definition == .bottomSheet, case .verse(let verse)? = request?.source, verse.chapter == chinese.reference,
                      let id = row(holding: verse, in: keyed) else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .task(id: contexts.target) {
                guard let target = contexts.target, target.verse.chapter == chinese.reference, !Task.isCancelled else { return }
                if let id = row(holding: target.verse, in: keyed) { proxy.scrollTo(id, anchor: .top) }
                if target.fraction > 0.01, keyed.contains(where: { $0.verses == [target.verse] }) {
                    marker = target
                    defer { if marker == target { marker = nil } }
                    do { try await Task.sleep(for: .milliseconds(60)) } catch { return }
                    proxy.scrollTo(AnchorMarker.id, anchor: .top)
                }
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled else { return }
                contexts.arrived(at: target)
            }
        }
    }

    /// The bottom sheet covers the lower page, so the last verses can scroll up clear of it.
    /// The side panel covers none of it.
    private var sheetCoversPage: Bool {
        definition == .bottomSheet && model.lookup.session.isPresented(in: .reader)
    }

    private func row(holding verse: VerseReference, in keyed: [Keyed]) -> Int? {
        keyed.first { $0.verses.contains(verse) }?.id
    }

    private func reportScroll(_ keyed: [Keyed]) {
        let rows = keyed.compactMap { entry in
            frames.rows[entry.id].map { ReaderRow(verses: entry.verses, minY: $0.minY, maxY: $0.maxY) }
        }
        contexts.reportScroll(rows, top: frames.top)
    }
}

/// Row frames as the page lays them out. A plain reference, so recording one does not redraw
/// the page.
private final class RowFrames {
    static let space = "chapterContent"
    var rows: [Int: CGRect] = [:]
    var top: CGFloat = 0
}

/// Caps the rows at regular width and centres them. Compact width adds nothing, so the page
/// is laid out exactly as before.
private struct CenteredColumn: ViewModifier {
    let cap: CGFloat?

    func body(content: Content) -> some View {
        if let cap {
            content
                .frame(maxWidth: cap)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

/// A tap between rows dismisses the lookup, for layouts whose rows do not handle taps there.
private struct BackgroundTap: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { action() }
        } else {
            content
        }
    }
}

private struct AnchorMarker: View {
    static let id = "studyTabs.anchorMarker"
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .frame(width: 1, height: 1)
                .id(Self.id)
                .position(x: 0.5, y: proxy.size.height * fraction + 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
