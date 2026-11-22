import BibleKit
import LibraryKit
import SwiftUI
import UIKit

extension View {
    /// The verse menu: hold here to save or remove the verse, copy it or share it, as
    /// Flutter's verse sheet does. The reader puts it on the verse number's column and the
    /// English line, not the Chinese text, where holding a word shows its definition.
    func verseMenu(_ verse: Verse) -> some View { modifier(VerseActions(verse: ReaderVerse(verse), part: .menu)) }

    /// Save and Copy as VoiceOver custom actions, for the whole verse row.
    func verseAccessibilityActions(_ verse: Verse) -> some View {
        modifier(VerseActions(verse: ReaderVerse(verse), part: .accessibility))
    }
}

private struct VerseActions: ViewModifier {
    enum Part { case menu, accessibility }

    let verse: ReaderVerse
    let part: Part
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    /// Optional so a verse shown outside the reader still works, without confirmations.
    @Environment(ReaderNotice.self) private var notice: ReaderNotice?
    @Environment(\.readerColors) private var colors

    @ViewBuilder func body(content: Content) -> some View {
        let isSaved = model.savedVerses.isSaved(verse.reference)
        switch part {
        case .menu:
            content.contextMenu {
                Button("Copy Verse", systemImage: "doc.on.doc", action: copy)
                ShareLink(item: verse.clipboardText) { Label("Share…", systemImage: "square.and.arrow.up") }
                Divider()
                if isSaved {
                    Button("Remove from Saved Verses", systemImage: "bookmark.slash", role: .destructive, action: toggleSaved)
                } else {
                    Button("Save Verse", systemImage: "bookmark", action: toggleSaved)
                }
                pinItem
            } preview: {
                preview
            }
        case .accessibility:
            content.accessibilityActions {
                Button(isSaved ? "Remove from saved verses" : "Save verse", action: toggleSaved)
                Button("Copy verse", action: copy)
                if contexts.pinChoices(for: place) == .pin { Button("Pin as tab", action: pin) }
            }
        }
    }

    /// The reference and the verse in the system font, cut to 120 characters, as the
    /// title and message of Flutter's sheet. A long verse with its English would not fit
    /// a lifted snapshot of the row, and the menu needs the reference anyway.
    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verse.reference.chineseTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.muted)
            Text(verse.preview)
                .font(.body)
                .foregroundStyle(colors.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 320, alignment: .leading)
        .background(colors.background)
    }

    private var place: ReaderPlace {
        ReaderPlace(bookAbbr: verse.reference.bookAbbr, chapter: verse.reference.chapter, verse: verse.reference.verse)
    }

    /// Pin as Tab; Go to Pinned Tab when a tab is already in this chapter; at the limit, a
    /// submenu to replace one of the eight. The active tab cannot be replaced: pinning never
    /// moves the reader, and replacing the page it shows would.
    @ViewBuilder private var pinItem: some View {
        switch contexts.pinChoices(for: place) {
        case .goTo(let id, let isActive):
            Button("Go to Pinned Tab", systemImage: "pin.fill") { model.perform(.select(id)) }
                .disabled(isActive)
                .accessibilityIdentifier("verseAction.goToTab")
        case .replace(let replacements):
            Menu {
                Section("Eight tabs are pinned. Choose one to replace with \(verse.reference.chineseTitle).") {
                    ForEach(replacements, id: \.tab.id) { replacement in
                        Button(replacement.tab.place.chineseTitle) {
                            withAnimation { contexts.replace(replacement.tab.id, with: place) }
                        }
                        .disabled(!replacement.available)
                    }
                }
            } label: {
                Label("Pin as Tab", systemImage: "pin")
            }
            .accessibilityIdentifier("verseAction.pinTab")
        case .pin:
            Button("Pin as Tab", systemImage: "pin", action: pin)
                .accessibilityIdentifier("verseAction.pinTab")
        case nil:
            EmptyView()
        }
    }

    private func pin() {
        // The first pin slides the strip in under the navigation bar.
        let result = withAnimation(.easeOut(duration: 0.25)) { contexts.pin(place) }
        switch result {
        case .pinned: notice?.show("Pinned as a tab")
        case .alreadyPinned(let id): model.perform(.select(id))
        case .full: notice?.show("Eight tabs are pinned")
        }
    }

    private func copy() {
        UIPasteboard.general.string = verse.clipboardText
        notice?.show("Verse copied")
    }

    private func toggleSaved() {
        switch model.savedVerses.toggle(verse) {
        case .saved?: notice?.show("Verse saved")
        case .removed?: notice?.show("Removed from saved verses")
        case nil: notice?.show("Saved verses could not be changed")
        }
    }
}

/// A small bookmark under the verse number for a saved verse. Drawn as an overlay so
/// saving never moves the text.
struct SavedVerseMark: View {
    let reference: VerseReference
    /// The verse number's point size; the mark sits just beneath it.
    let numberSize: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        if model.savedVerses.isSaved(LibraryReference(reference)) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: numberSize * 0.75, weight: .semibold))
                .foregroundStyle(colors.accent)
                .offset(y: numberSize * 1.1)
                .transition(.opacity)
                .accessibilityHidden(true)
        }
    }
}

/// The reader's brief confirmations ("Verse saved"). A new message replaces the one showing.
@Observable @MainActor final class ReaderNotice {
    struct Message: Equatable {
        let id: Int
        let text: String
    }

    private(set) var message: Message?
    private var count = 0

    func show(_ text: String) {
        count += 1
        message = Message(id: count, text: text)
    }

    func expire(_ shown: Message) {
        if message == shown { message = nil }
    }
}

/// The confirmation, in a glass capsule above the chapter buttons for two seconds, like
/// Flutter's floating snackbar. It takes no taps, so it never blocks the reader. A custom
/// surface because SwiftUI has no stock snackbar; it uses system glass, as the More tab's
/// undo bar does.
struct ReaderNoticeBar: View {
    @Environment(ReaderNotice.self) private var notice: ReaderNotice?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let notice, let message = notice.message {
                Text(message.text)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.horizontal, 24)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task(id: message.id) {
                        AccessibilityNotification.Announcement(message.text).post()
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        notice.expire(message)
                    }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: notice?.message)
        .allowsHitTesting(false)
        // Leaving the reader cancels the timer above; the message must not come back with it.
        .onDisappear { if let message = notice?.message { notice?.expire(message) } }
    }
}
