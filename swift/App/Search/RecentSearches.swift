import SwiftUI

/// Up to 20 recent searches as chips, newest first, eight at a time until expanded, as in
/// Flutter. Tap one to search again; hold it to remove it. With none yet, a short prompt.
struct RecentSearches: View {
    private static let collapsedCount = 8

    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var confirmsClear = false

    var body: some View {
        let history = model.search.history
        if history.isEmpty {
            ContentUnavailableView {
                Label("搜索当前语言或英文经文", systemImage: "magnifyingglass")
            }
        } else {
            let overflow = history.count > Self.collapsedCount
            let visible = overflow && !expanded ? Array(history.prefix(Self.collapsedCount)) : history
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("最近搜索")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.muted)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { confirmsClear = true } label: {
                            Image(systemName: "trash")
                                .frame(width: 44, height: 44)
                        }
                        .foregroundStyle(colors.muted)
                        .accessibilityLabel("Clear all recent searches")
                    }
                    ChipFlow(maxItemFraction: 0.6) {
                        ForEach(visible, id: \.self) { query in
                            HistoryChip(query: query)
                        }
                        if overflow {
                            expandButton
                        }
                    }
                    // Chips carry their own touch padding; pull the row back to the text's edge.
                    .padding(.horizontal, -4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .alert("Clear all recent searches?", isPresented: $confirmsClear) {
                Button("Cancel", role: .cancel) {}
                Button("Clear", role: .destructive) { model.search.clearHistory() }
            }
        }
    }

    private var expandButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { expanded.toggle() }
        } label: {
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.muted)
                .rotationEffect(.degrees(expanded ? 180 : 0))
                .frame(width: 32, height: 32)
                .background(colors.chipFill, in: .circle)
                .overlay(Circle().strokeBorder(colors.border, lineWidth: 0.5))
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(expanded ? "Show fewer recent searches" : "Show all recent searches")
    }
}

private struct HistoryChip: View {
    let query: String
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        Button { model.search.search(query) } label: {
            Text(query)
                .font(.subheadline)
                .lineLimit(1)
                .foregroundStyle(colors.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(colors.chipFill, in: .capsule)
                .overlay(Capsule().strokeBorder(colors.border, lineWidth: 0.5))
                // Reaches 44 pt tall with the text at the default size.
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Remove from Recent Searches", systemImage: "trash", role: .destructive) { remove() }
        }
        .accessibilityHint("Searches again")
        .accessibilityAction(named: "Remove from recent searches") { remove() }
    }

    private func remove() {
        withAnimation { model.search.removeFromHistory(query) }
    }
}

private extension ReaderColors {
    /// Flutter's `groupedFill`: the surface, or the divider tint where the surface is the page.
    var chipFill: Color { surface == background ? divider : surface }
}

/// Lays chips out in rows, wrapping at the available width. No chip is wider than
/// `maxItemFraction` of the row, so a long query truncates instead of filling a line.
private struct ChipFlow: Layout {
    var maxItemFraction: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let layout = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? layout.width, height: layout.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrange(width: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, layout.frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], width: CGFloat, height: CGFloat) {
        let itemLimit = width.isFinite ? width * maxItemFraction : nil
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if let itemLimit, size.width > itemLimit {
                size = subview.sizeThatFits(ProposedViewSize(width: itemLimit, height: nil))
            }
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x)
        }
        return (frames, widest, y + rowHeight)
    }
}
