import BibleKit
import CoreTransferable
import LibraryKit
import SwiftUI
import UniformTypeIdentifiers

struct SavedWordsView: View {
    @Environment(AppModel.self) private var model
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<SavedWord.ID>()

    private var isSelecting: Bool { editMode.isEditing }

    var body: some View {
        let saved = model.savedWords
        let grouped = GroupedColors(theme: model.settings.theme)
        let selected = saved.words.filter { selection.contains($0.id) }
        Group {
            if saved.isUnreadable {
                ContentUnavailableView {
                    Label("Saved words could not be read", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("They are still stored on this iPhone and nothing was deleted.")
                } actions: {
                    Button("Try Again") { withAnimation { saved.load() } }
                        .accessibilityIdentifier("savedWords.tryAgain")
                }
            } else if saved.words.isEmpty {
                ContentUnavailableView {
                    Label("No saved words yet", systemImage: "star")
                } description: {
                    Text("Look up a word in the Bible or a Listen transcript, then tap the star beside its pinyin.")
                }
            } else {
                List(selection: $selection) {
                    ForEach(saved.words) { word in
                        NavigationLink(value: MoreRoute.savedWord(word.id)) { SavedWordCell(word: word) }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation { saved.remove(word.id) }
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                            .contextMenu { AnkiExportLink(words: [word]) }
                    }
                    .listRowBackground(grouped?.row)
                }
                .id(model.settings.theme)
                .scrollContentBackground(grouped == nil ? .automatic : .hidden)
                .readableContentMargins()
            }
        }
        .environment(\.editMode, $editMode)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { grouped?.background.ignoresSafeArea() }
        .safeAreaInset(edge: .bottom) {
            if let undo = saved.undo, !isSelecting {
                UndoBar(message: "Word removed", tokenID: undo.id,
                        undo: { saved.undoRemoval() }, expire: { saved.expire(undo) })
            }
        }
        .animation(.default, value: saved.undo)
        .navigationTitle(isSelecting ? selectionTitle(selected.count) : "Saved Words")
        .toolbarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isSelecting)
        .toolbar(isSelecting ? .hidden : .automatic, for: .tabBar)
        .toolbar {
            if isSelecting {
                ToolbarItem(placement: .topBarLeading) {
                    let allSelected = selected.count == saved.words.count
                    Button(allSelected ? "Deselect All" : "Select All") {
                        selection = allSelected ? [] : Set(saved.words.map(\.id))
                    }
                    .accessibilityIdentifier("savedWords.selectAll")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", role: .confirm) { endSelecting() }
                        .accessibilityIdentifier("savedWords.done")
                }
                ToolbarItem(placement: .bottomBar) {
                    AnkiExportLink(words: selected)
                        .labelStyle(.titleAndIcon)
                        .disabled(selected.isEmpty)
                        .accessibilityIdentifier("savedWords.exportAnki")
                }
            } else if !saved.isUnreadable, !saved.words.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Select") { withAnimation { editMode = .active } }
                        .accessibilityIdentifier("savedWords.select")
                }
            }
        }
        .onChange(of: saved.words.isEmpty) { _, isEmpty in if isEmpty { endSelecting() } }
        .onDisappear {
            if let undo = saved.undo { saved.expire(undo) }
            endSelecting()
        }
    }

    private func selectionTitle(_ count: Int) -> String {
        count == 0 ? "Select Words" : count == 1 ? "1 Selected" : "\(count) Selected"
    }

    private func endSelecting() {
        withAnimation {
            editMode = .inactive
            selection = []
        }
    }
}

/// Shares the words as an Anki CSV for importing into desktop Anki, where each column can go to
/// any field of any note type.
struct AnkiExportLink: View {
    let words: [SavedWord]

    var body: some View {
        ShareLink(item: AnkiCSVFile(words: words), preview: SharePreview(title)) {
            Label("Export for Anki", systemImage: "square.and.arrow.up")
        }
    }

    private var title: String {
        words.count == 1 ? "Anki card for \(words[0].word)" : "Anki cards for \(words.count) saved words"
    }
}

/// The Anki CSV as a file for the share sheet, so Save to Files and AirDrop receive a .csv.
/// It is built and written to the temporary folder only when a destination asks for it.
private struct AnkiCSVFile: Transferable {
    let words: [SavedWord]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let url = URL.temporaryDirectory.appending(path: "Acquiro Saved Words.csv")
            try Data((AnkiExport.csv(file.words) ?? "").utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

private struct SavedWordCell: View {
    let word: SavedWord
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(word.word)
                    .font(typeface.font(size: ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(22)))
                    .foregroundStyle(.primary)
                if !word.pinyin.isEmpty {
                    Text(word.pinyin).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if word.contexts.count > 1 {
                    Text(word.contextCount)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            if let first = word.definition.first {
                Text(first)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct SavedWordDetailView: View {
    let id: SavedWord.ID
    @Environment(AppModel.self) private var model
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        Group {
            if let word = model.savedWords.word(id: id) {
                List {
                    Section { header(word) }
                        .listRowBackground(grouped?.row)
                    if !word.definition.isEmpty {
                        Section("Definition") { definition(word.definition) }
                            .listRowBackground(grouped?.row)
                    }
                    Section("Saved from \(word.contextCount)") {
                        ForEach(word.contexts, id: \.source) { context in
                            ContextRow(word: word.word, context: context)
                        }
                    }
                    .listRowBackground(grouped?.row)
                }
                .id(model.settings.theme)
                .scrollContentBackground(grouped == nil ? .automatic : .hidden)
                .readableContentMargins()
            } else {
                ContentUnavailableView("Word removed", systemImage: "star.slash",
                                       description: Text("This word is no longer in Saved Words."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { grouped?.background.ignoresSafeArea() }
        .navigationTitle(model.savedWords.word(id: id)?.word ?? "Saved Word")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if let word = model.savedWords.word(id: id) {
                ToolbarItem(placement: .topBarTrailing) {
                    AnkiExportLink(words: [word])
                        .accessibilityIdentifier("savedWord.exportAnki")
                }
            }
        }
    }

    private func header(_ word: SavedWord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(word.word)
                .font(typeface.font(size: ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(40)))
                .fontWeight(.semibold)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            if !word.pinyin.isEmpty {
                Text(word.pinyin)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .accessibilityLabel("Pinyin \(word.pinyin)")
            }
        }
        .padding(.vertical, 6)
    }

    private func definition(_ glosses: [String]) -> some View {
        ForEach(Array(glosses.enumerated()), id: \.offset) { index, gloss in
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(index + 1).")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 26, alignment: .leading)
                Text(gloss)
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct ContextRow: View {
    let word: String
    let context: SavedWordContext
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Where the verse opens in Reading. A transcript passage has none.
    private var location: SavedVerseRow.Location? {
        guard let reference = context.reference else { return nil }
        return BookID(rawValue: reference.bookAbbr).map {
            SavedVerseRow.Location(book: $0, chapter: reference.chapter, verse: reference.verse)
        }
    }

    var body: some View {
        if let location {
            Button { model.show(location) } label: { cell }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the verse in the Bible tab")
        } else {
            cell
        }
    }

    private var cell: some View {
        VStack(alignment: .leading, spacing: 4) {
            source
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(highlighted)
                .font(typeface.font(size: ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(17)))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The verse's reference, or the transcript's label after a waveform so it reads as Listen.
    @ViewBuilder private var source: some View {
        if let reference = context.reference {
            Text(reference.chineseTitle)
        } else if let label = context.transcriptLabel {
            Label(label, systemImage: "waveform")
                .accessibilityLabel("Transcript, \(label)")
        }
    }

    /// The verse with each occurrence of the word in bold and the reader's accent.
    private var highlighted: AttributedString {
        var text = AttributedString(context.text)
        guard !word.isEmpty else { return text }
        var searchStart = text.startIndex
        while searchStart < text.endIndex, let range = text[searchStart...].range(of: word) {
            text[range].inlinePresentationIntent = .stronglyEmphasized
            text[range].foregroundColor = colors.accent
            searchStart = range.upperBound
        }
        return text
    }
}
