import LibraryKit
import SwiftUI

struct SavedVersesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let saved = model.savedVerses
        let grouped = GroupedColors(theme: model.settings.theme)
        Group {
            if saved.isUnreadable {
                ContentUnavailableView {
                    Label("Saved verses could not be read", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("They are still stored on this iPhone and nothing was deleted.")
                } actions: {
                    Button("Try Again") { withAnimation { saved.reload() } }
                        .accessibilityIdentifier("savedVerses.tryAgain")
                }
            } else if saved.rows.isEmpty {
                ContentUnavailableView {
                    Label("No saved verses yet", systemImage: "bookmark")
                } description: {
                    Text("Hold a verse, then choose Save Verse.")
                }
            } else {
                List {
                    ForEach(saved.rows) { row in
                        Group {
                            if let location = row.location {
                                Button { model.show(location) } label: { SavedVerseCell(row: row) }
                                    .accessibilityHint("Opens the verse in the Bible tab")
                            } else {
                                SavedVerseCell(row: row)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withAnimation { saved.remove(row.id) }
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                    .listRowBackground(grouped?.row)
                }
                .id(model.settings.theme)
                .scrollContentBackground(grouped == nil ? .automatic : .hidden)
                .readableContentMargins()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { grouped?.background.ignoresSafeArea() }
        .safeAreaInset(edge: .bottom) {
            if let undo = saved.undo {
                UndoBar(message: "Verse removed", tokenID: undo.id,
                        undo: { saved.undoRemoval() }, expire: { saved.expire(undo) })
            }
        }
        .animation(.default, value: saved.undo)
        .navigationTitle("Saved Verses")
        .toolbarTitleDisplayMode(.inline)
        .onDisappear { if let undo = saved.undo { saved.expire(undo) } }
    }
}

private struct SavedVerseCell: View {
    let row: SavedVerseRow
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(row.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            if !row.text.isEmpty {
                Text(row.text)
                    .font(typeface.font(size: ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(17)))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            if let note = row.note {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The bar after a swipe removal, with Undo for six seconds.
struct UndoBar: View {
    let message: String
    let tokenID: Int
    let undo: () -> Void
    let expire: () -> Void

    var body: some View {
        HStack {
            Text(message)
            Spacer(minLength: 16)
            Button("Undo") { withAnimation { undo() } }
                .fontWeight(.semibold)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: tokenID) {
            AccessibilityNotification.Announcement(message).post()
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            withAnimation { expire() }
        }
    }
}
