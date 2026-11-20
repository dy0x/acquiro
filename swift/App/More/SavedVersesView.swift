import LibraryKit
import SwiftUI

/// Saved verses: the reference and the text saved with it. Tap to read the verse on the
/// Bible tab, swipe to remove with a short chance to undo. Saving arrives with the
/// reader's verse menu; until then the list shows verses brought across from the old app.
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
                }
            } else if saved.rows.isEmpty {
                ContentUnavailableView {
                    Label("No saved verses yet", systemImage: "bookmark")
                } description: {
                    Text("Hold a verse, then choose Save verse.")
                }
            } else {
                List {
                    ForEach(saved.rows) { row in
                        Group {
                            if let location = row.location {
                                Button { model.show(location) } label: { SavedVerseCell(row: row) }
                                    .accessibilityHint("Opens the verse in the Bible tab")
                            } else {
                                // Not in this Bible: nothing to open, but it can still be removed.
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
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { grouped?.background.ignoresSafeArea() }
        .safeAreaInset(edge: .bottom) {
            if let undo = saved.undo { UndoBar(token: undo) }
        }
        .animation(.default, value: saved.undo)
        .navigationTitle("Saved Verses")
        .toolbarTitleDisplayMode(.inline)
        // The undo is for the removal just made; it does not wait for a later visit.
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

/// "Verse removed" with Undo, above the tab bar for a few seconds. A custom surface
/// because SwiftUI has no stock snackbar; it uses system glass, as the tab bar does.
private struct UndoBar: View {
    let token: SavedVersesModel.UndoToken
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Text("Verse removed")
            Spacer(minLength: 16)
            Button("Undo") { withAnimation { model.savedVerses.undoRemoval() } }
                .fontWeight(.semibold)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: token.id) {
            AccessibilityNotification.Announcement("Verse removed").post()
            // A new removal cancels this wait and starts its own; a cancelled wait expires nothing.
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            withAnimation { model.savedVerses.expire(token) }
        }
    }
}
