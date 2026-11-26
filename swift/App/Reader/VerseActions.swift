import BibleKit
import LibraryKit
import SwiftUI
import UIKit

extension View {
    func verseMenu(_ verse: Verse) -> some View { modifier(VerseActions(verse: ReaderVerse(verse), part: .menu)) }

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
    @Environment(ReaderNotice.self) private var notice: ReaderNotice?
    @Environment(\.readerColors) private var colors

    @ViewBuilder func body(content: Content) -> some View {
        let isSaved = model.savedVerses.isSaved(verse.reference)
        switch part {
        case .menu:
            content.contextMenu {
                let bilingual = bilingualText
                Button("Copy Verse", systemImage: "doc.on.doc", action: copy)
                if let bilingual {
                    Button("Copy with English", systemImage: "doc.on.doc") { copyWithEnglish(bilingual) }
                }
                ShareLink(item: verse.clipboardText) { Label("Share…", systemImage: "square.and.arrow.up") }
                if let bilingual {
                    ShareLink(item: bilingual) { Label("Share with English…", systemImage: "square.and.arrow.up") }
                }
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
                if let bilingual = bilingualText { Button("Copy verse with English") { copyWithEnglish(bilingual) } }
                if contexts.pinChoices(for: place) == .pin { Button("Pin as tab", action: pin) }
            }
        }
    }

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
        let result = withAnimation(.easeOut(duration: 0.25)) { contexts.pin(place) }
        switch result {
        case .pinned: notice?.show("Pinned as a tab")
        case .alreadyPinned(let id): model.perform(.select(id))
        case .full: notice?.show("Eight tabs are pinned")
        }
    }

    private var bilingualText: String? { model.reader?.english.flatMap(verse.bilingualText(english:)) }

    private func copy() {
        UIPasteboard.general.string = verse.clipboardText
        notice?.show("Verse copied")
    }

    private func copyWithEnglish(_ bilingual: String) {
        UIPasteboard.general.string = bilingual
        notice?.show("Verse copied with English")
    }

    private func toggleSaved() {
        switch model.savedVerses.toggle(verse) {
        case .saved?: notice?.show("Verse saved")
        case .removed?: notice?.show("Removed from saved verses")
        case nil: notice?.show("Saved verses could not be changed")
        }
    }
}

struct SavedVerseMark: View {
    let reference: VerseReference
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
        .onDisappear { if let message = notice?.message { notice?.expire(message) } }
    }
}
