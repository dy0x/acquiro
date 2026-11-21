import ListenKit
import SwiftUI
import UIKit

/// Screens pushed inside the Listen tab's navigation stack.
enum ListenRoute: Hashable {
    case savedTranscripts
    case transcript(UUID)

    @MainActor @ViewBuilder var destination: some View {
        switch self {
        case .savedTranscripts: SavedTranscriptsView()
        case .transcript(let id): SavedTranscriptScreen(id: id)
        }
    }
}

/// Saved sessions, newest first: finished ones and ones an interruption, a failure or a quit cut
/// short. The session being recorded is not listed. Tap to read, swipe to delete. Flutter's
/// `SavedTranscriptsScreen`.
struct SavedTranscriptsView: View {
    @Environment(AppModel.self) private var app
    @State private var sessions: [TranscriptSession]?
    @State private var loadError: String?
    @State private var pendingDelete: SavedTranscriptRow?
    @State private var deleteError: String?

    var body: some View {
        let snapshot = app.listen.snapshot
        Group {
            if let sessions {
                let rows = SavedTranscripts.rows(sessions, snapshot: snapshot)
                if rows.isEmpty, loadError == nil {
                    ContentUnavailableView {
                        Label("No Saved Transcripts", systemImage: "waveform")
                    } description: {
                        Text("Your transcripts will appear here after listening.")
                    }
                } else {
                    List {
                        if let loadError {
                            Section { LoadFailure(message: loadError) { Task { await load() } } }
                        }
                        Section {
                            ForEach(rows) { row in
                                NavigationLink(value: ListenRoute.transcript(row.id)) { SavedTranscriptCell(row: row) }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        if SavedTranscripts.canDelete(row.id, snapshot: snapshot) {
                                            // Not `role: .destructive`: the row stays until the
                                            // deletion is confirmed.
                                            Button { pendingDelete = row } label: { Label("Delete", systemImage: "trash") }
                                                .tint(.red)
                                        }
                                    }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .accessibilityIdentifier("listen.saved.list")
                }
            } else if let loadError {
                ContentUnavailableView {
                    Label("Could Not Load Transcripts", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("Retry") { Task { await load() } }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Saved Transcripts")
        .toolbarTitleDisplayMode(.inline)
        .refreshable { await load() }
        // Again on every return from a transcript (it may have been deleted) and whenever a
        // recording starts or ends (an ended one joins the list).
        .task(id: snapshot?.status) { await load() }
        .confirmDeletion(of: $pendingDelete) { row in await delete(row.id) }
        .alert("Unable to delete this transcript", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(deleteError ?? "") }
    }

    private func load() async {
        do {
            let loaded = try await app.listen.savedSessions()
            withAnimation { sessions = loaded }
            loadError = nil
        } catch is CancellationError {
        } catch {
            // The list already shown stays, with the reason above it.
            loadError = "Unable to load saved transcripts. \(error.localizedDescription)"
        }
    }

    private func delete(_ id: UUID) async {
        do {
            try await app.listen.deleteSession(id)
            withAnimation { sessions?.removeAll { $0.id == id } }
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

private struct SavedTranscriptCell: View {
    let row: SavedTranscriptRow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(row.title)
                .font(.body)
                .foregroundStyle(.primary)
            Text(row.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let status = row.status {
                Label(status, systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct LoadFailure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("Retry", action: retry)
                .frame(minHeight: 44)
        }
    }
}

/// One saved session, read with the same transcript view as a live one (word lookup included),
/// with Copy and Delete. Flutter's `SavedTranscriptScreen`.
struct SavedTranscriptScreen: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.loading
    @State private var pendingDelete: SavedTranscriptRow?
    @State private var deleteError: String?
    @State private var copied = 0
    @State private var copiedRecently = false

    private enum Phase {
        case loading, loaded(TranscriptSession), missing, failed(String)
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded(let session):
                LiveTranscriptView(session: session, isLive: false)
                    .id(session.id)
                    .overlay { WordPeekLayer(lookup: app.lookup, bottomReserve: 0) }
            case .missing:
                ContentUnavailableView("Transcript Not Found", systemImage: "doc.questionmark",
                                       description: Text("It may have been deleted."))
            case .failed(let message):
                ContentUnavailableView {
                    Label("Unable to Load This Transcript", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Retry") { Task { await load() } }
                }
            }
        }
        .navigationTitle(title)
        .toolbarTitleDisplayMode(.inline)
        .transcriptSettingsButton(locale: loadedLocale)
        .toolbar {
            if case .loaded(let session) = phase {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = SavedTranscripts.copyText(session)
                        copied += 1
                        copiedRecently = true
                        AccessibilityNotification.Announcement("Transcript copied").post()
                    } label: {
                        Label("Copy Transcript", systemImage: copiedRecently ? "checkmark" : "doc.on.doc")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .disabled(session.finalSegments.isEmpty)
                    .accessibilityIdentifier("listen.saved.copy")
                    Button {
                        pendingDelete = SavedTranscripts.rows([session], snapshot: nil).first
                    } label: {
                        Label("Delete Transcript", systemImage: "trash")
                    }
                    .disabled(!SavedTranscripts.canDelete(session.id, snapshot: app.listen.snapshot))
                    .accessibilityIdentifier("listen.saved.delete")
                }
            }
        }
        .sensoryFeedback(.success, trigger: copied)
        .task { await load() }
        // The checkmark goes back to the copy icon after a moment.
        .task(id: copied) {
            guard copied > 0 else { return }
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            copiedRecently = false
        }
        // A definition opened here belongs to this transcript; it does not follow back to the list.
        .onDisappear { app.lookup.dismissIfPresented() }
        .confirmDeletion(of: $pendingDelete) { _ in await delete() }
        .alert("Unable to delete this transcript", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(deleteError ?? "") }
    }

    private var loadedLocale: TranscriptLocale? {
        if case .loaded(let session) = phase { session.locale } else { nil }
    }

    private var title: String {
        if case .loaded(let session) = phase { session.title } else { "Transcript" }
    }

    private func load() async {
        do {
            phase = try await app.listen.savedSession(id).map(Phase.loaded) ?? .missing
        } catch is CancellationError {
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func delete() async {
        do {
            try await app.listen.deleteSession(id)
            dismiss()
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

private extension View {
    /// "Delete transcript?" with a destructive Delete, as Flutter's alert asks.
    func confirmDeletion(of row: Binding<SavedTranscriptRow?>,
                         perform: @escaping (SavedTranscriptRow) async -> Void) -> some View {
        // An alert, as Flutter asks: a confirmationDialog anchors to the row or toolbar button
        // on iPhone and floated over the list at gate 5.
        alert("Delete transcript?", isPresented: Binding(
            get: { row.wrappedValue != nil }, set: { if !$0 { row.wrappedValue = nil } }),
              presenting: row.wrappedValue) { target in
            Button("Delete", role: .destructive) { Task { await perform(target) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This saved transcript will be permanently removed.")
        }
    }
}
