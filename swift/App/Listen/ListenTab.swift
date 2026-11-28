import ListenKit
import LookupKit
import SettingsKit
import SwiftUI

struct ListenTab: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let panel = app.listen.panel {
                    if let notice = panel.notice {
                        HStack {
                            Label(notice.message, systemImage: "info.circle")
                            Spacer()
                            if let action = notice.action {
                                Button(action == .openSettings ? "Settings" : "Retry") {
                                    if action == .openSettings {
                                        openURL(URL(string: UIApplication.openSettingsURLString)!)
                                    } else { Task { await app.listen.start() } }
                                }
                            }
                        }
                        .font(.callout)
                        .padding()
                        .accessibilityIdentifier("listen.notice")
                    }
                    if let transcript = panel.transcript {
                        LiveTranscriptView(session: transcript.session, isLive: transcript.isLive)
                            .id(transcript.session.id)
                    } else {
                        ContentUnavailableView {
                            Label("Follow along in Chinese", systemImage: "waveform")
                        } description: {
                            Text(panel.unavailableReason ?? "Listen to a lecture or sermon. You can switch to Bible while listening continues.")
                        }
                    }
                    // While recording, Pause/Resume and Stop live in the recording bar above the tab bar.
                    if case .recording = panel.controls {} else { controls(panel) }
                } else if let error = app.listen.openingError {
                    ContentUnavailableView {
                        Label("Could not open transcripts", systemImage: "exclamationmark.triangle")
                    } description: { Text(error) } actions: {
                        Button("Retry") { Task { await app.listen.load() } }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Listen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .transcriptSettingsButton(locale: app.listen.panel?.transcript?.session.locale ?? app.listen.panel?.selectedLocale)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: ListenRoute.savedTranscripts) {
                        Label("Saved Transcripts", systemImage: "list.bullet")
                    }
                    .accessibilityIdentifier("listen.saved")
                }
            }
            .navigationDestination(for: ListenRoute.self) { $0.destination }
            .task { await app.listen.load() }
            .overlay { WordPeekLayer(lookup: app.lookup, bottomReserve: 0) }
        }
        .definitionSheet(app.lookup, host: .transcript)
    }

    @ViewBuilder private func controls(_ panel: ListenPanel) -> some View {
        VStack(spacing: 12) {
            switch panel.controls {
            case .start(let enabled):
                if let selected = panel.selectedLocale {
                    Picker("Spoken Chinese", selection: Binding(
                        get: { selected }, set: { app.listen.chosenLocale = $0 })) {
                        ForEach(panel.locales, id: \.locale.identifier) { option in
                            Text(option.name).tag(option.locale)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("listen.locale")
                }
                Button { Task { await app.listen.start() } } label: {
                    Label("Start listening", systemImage: "mic").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(!enabled)
                .accessibilityIdentifier("listen.start")
                Text("Transcription stays on your iPhone. Audio is not saved.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            case .preparing(let progress, let canCancel):
                Text(panel.statusLabel).font(.callout).foregroundStyle(.secondary)
                if let progress, progress > 0 { ProgressView(value: progress) } else { ProgressView() }
                Text("The Chinese model may need to download before your first session.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Cancel") { Task { await app.listen.stop() } }
                    .buttonStyle(.glass)
                    .disabled(!canCancel)
            case .saving:
                ProgressView(panel.statusLabel)
            case .recording:
                EmptyView()
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
    }
}

struct LiveTranscriptView: View {
    let session: TranscriptSession
    let isLive: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var following = TranscriptFollowing()
    /// Room under the newest text for Return to live, so it never has to cover the last words.
    private static let returnButtonRoom: CGFloat = 72
    private var sheetOpen: Bool { app.lookup.isPresented && app.lookup.selection?.transcriptPassage != nil }
    private var context: TranscriptFollowing.Context {
        .init(finalCount: lines.filter(\.segment.isFinal).count, isLive: isLive, lookupOpen: sheetOpen)
    }
    /// The lines as shown, cleaned for display. The saved segments keep exactly what was heard.
    private var lines: [TranscriptChunks.Line] {
        TranscriptChunks.lines(session.segments)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if session.interrupted {
                        Label("This session was interrupted. Some speech may be missing.", systemImage: "info.circle")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if case .unavailable = app.lookup.status {
                        Label("Dictionary unavailable. You can still read the transcript.", systemImage: "info.circle")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if session.segments.isEmpty {
                        Text(isLive ? "Listening for Chinese speech…" : "No speech was transcribed.")
                            .foregroundStyle(.secondary)
                    }
                    let settings = app.transcript.settings
                    let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
                    let pointSize = metrics.scaled(settings.transcriptFontSize)
                    let englishSize = metrics.scaled(settings.transcriptEnglishFontSize)
                    ForEach(lines, id: \.segment.id) { line in
                        let passage = line.segment
                        VStack(alignment: .leading, spacing: 6) {
                            Text(TranscriptFormatting.timestamp(milliseconds: passage.startMs))
                                .font(.caption).foregroundStyle(.secondary)
                            LookupPassageText(line: line, session: session.id, sessionTitle: session.title, pointSize: pointSize,
                                              showPinyin: settings.transcriptShowPinyin,
                                              toneColoring: settings.transcriptToneColoring)
                            if settings.transcriptShowTranslation, TranscriptEnglishLine.translates(passage.text) {
                                TranscriptEnglishText(passage: passage, locale: session.locale, pointSize: englishSize)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Color.clear.frame(height: 1).id("live-end")
                    Color.clear.containerRelativeFrame(.vertical) { height, _ in sheetOpen ? height * 0.5 : 0 }
                }
                .padding(20)
            }
            .accessibilityIdentifier("listen.transcript")
            .contentMargins(.bottom, isLive ? Self.returnButtonRoom : 0, for: .scrollContent)
            // Not a zero-distance DragGesture on the scroll view: that took touches from the words' hold recogniser at gate 5.
            .onScrollPhaseChange { _, phase in send(.scrollPhaseChanged(.init(phase)), proxy) }
            .onScrollGeometryChange(for: TranscriptFollowing.Spot.self) { geometry in
                TranscriptFollowing.Spot(offset: geometry.contentOffset.y,
                                         visibleBottom: geometry.visibleRect.maxY - geometry.contentInsets.bottom,
                                         contentHeight: geometry.contentSize.height)
            } action: { _, spot in send(.scrolled(spot), proxy) }
            .onChange(of: session.segments) {
                showTranscriptToLookup()
                send(.segmentsChanged, proxy)
            }
            .onAppear(perform: showTranscriptToLookup)
            .onDisappear { app.lookup.hideTranscript(session.id) }
            .onChange(of: session.id) { old, _ in
                app.lookup.hideTranscript(old)
                showTranscriptToLookup()
            }
            .onChange(of: app.lookup.isPresented) { send(.lookupPresentedChanged, proxy) }
            .onChange(of: app.lookup.reveal) { _, request in
                guard case .transcript(let passage)? = request?.source else { return }
                // A line saved before it was joined onto the line before it scrolls to the line that shows it.
                let id = TranscriptChunks.lineID(containing: passage.passageID, in: session.segments) ?? passage.passageID
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .overlay(alignment: .bottomTrailing) {
                ZStack {
                    if let button = following.returnButton(in: context) {
                        returnToLive(button) { send(.returnToLiveTapped, proxy) }
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .bottomTrailing).combined(with: .opacity))
                    }
                }
                .padding(16)
                .animation(.snappy(duration: 0.2), value: following.isFollowing)
            }
        }
    }

    /// Previous and next in the word sheet step through the lines as shown here, including new ones as they arrive.
    private func showTranscriptToLookup() {
        app.lookup.showTranscript(lines, session: session.id, sessionTitle: session.title)
    }

    private func send(_ event: TranscriptFollowing.Event, _ proxy: ScrollViewProxy) {
        switch following.handle(event, in: context) {
        case nil: break
        case .scrollToEnd: proxy.scrollTo("live-end", anchor: .bottom)
        case .dismissLookupAndJumpToEnd:
            app.lookup.dismissIfPresented()
            var jump = Transaction()
            jump.disablesAnimations = true
            withTransaction(jump) { proxy.scrollTo("live-end", anchor: .bottom) }
        }
    }

    private func returnToLive(_ button: TranscriptFollowing.ReturnButton, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if let title = button.title {
                Label(title, systemImage: "arrow.down").monospacedDigit()
            } else {
                Image(systemName: "arrow.down")
            }
        }
        .buttonStyle(.glass)
        .buttonBorderShape(button.title == nil ? .circle : .capsule)
        .controlSize(.large)
        .accessibilityLabel(button.accessibilityLabel)
        .accessibilityIdentifier("listen.returnToLive")
    }
}

private extension TranscriptFollowing.ScrollPhase {
    init(_ phase: ScrollPhase) {
        switch phase {
        case .idle: self = .idle
        case .interacting: self = .dragging
        case .decelerating: self = .coasting
        case .tracking, .animating: self = .other
        @unknown default: self = .other
        }
    }
}
