import ListenKit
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
    @State private var phase: ScrollPhase = .idle
    @State private var spot = ScrollSpot(offset: 0, atBottom: true)
    @State private var gestureStart: CGFloat = 0
    private var userScrolling: Bool { phase == .interacting || phase == .decelerating }
    /// Room under the newest text for Return to live, so it never has to cover the last words.
    private static let returnButtonRoom: CGFloat = 72
    /// How far above the end still counts as the bottom. Following parks the newest text about 20pt above the end
    /// (the list's padding), so this leaves roughly a 24pt nudge before following stops.
    private static let bottomTolerance: CGFloat = 44
    private var finalCount: Int { session.segments.filter(\.isFinal).count }
    private var sheetOpen: Bool { app.lookup.isPresented && app.lookup.selection?.transcriptPassage != nil }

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
                    ForEach(TranscriptChunks.split(session.segments), id: \.id) { passage in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(TranscriptFormatting.timestamp(milliseconds: passage.startMs))
                                .font(.caption).foregroundStyle(.secondary)
                            LookupPassageText(passage: passage, session: session.id, sessionTitle: session.title, pointSize: pointSize,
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
            // Only the reader's own scroll stops or resumes following. A drag up off the bottom stops it at once. After
            // the finger lifts, a fling's bounce moves up too, and new text can land mid-bounce, so a scroll that
            // coasted is judged when it comes to rest: above where the gesture began stops following.
            .onScrollPhaseChange { old, new in
                phase = new
                if new == .interacting, old != .decelerating { gestureStart = spot.offset }
                guard new == .idle, old == .interacting || old == .decelerating else { return }
                if spot.atBottom {
                    if !sheetOpen { following.reachedBottom(isLive: isLive) }
                    // Lines that arrived during the scroll were held back; catch up to them.
                    if isLive && following.isFollowing { proxy.scrollTo("live-end", anchor: .bottom) }
                } else if spot.offset < gestureStart {
                    following.stop(finalCount: finalCount, isLive: isLive)
                }
            }
            .onScrollGeometryChange(for: ScrollSpot.self) { geometry in
                ScrollSpot(offset: geometry.contentOffset.y,
                           atBottom: geometry.visibleRect.maxY - geometry.contentInsets.bottom
                               >= geometry.contentSize.height - Self.bottomTolerance)
            } action: { old, new in
                spot = new
                guard userScrolling else { return }
                if new.atBottom {
                    if !sheetOpen { following.reachedBottom(isLive: isLive) }
                } else if phase == .interacting, new.offset < old.offset {
                    following.stop(finalCount: finalCount, isLive: isLive)
                }
            }
            .onChange(of: session.segments) {
                // Not while the reader scrolls: following waits, then catches up when the scroll rests.
                if isLive && following.isFollowing && !userScrolling { proxy.scrollTo("live-end", anchor: .bottom) }
            }
            .onChange(of: app.lookup.isPresented) {
                if sheetOpen { following.stop(finalCount: finalCount, isLive: isLive) }
            }
            .onChange(of: app.lookup.passageReveal) {
                guard let request = app.lookup.passageReveal else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(request.passageID, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .overlay(alignment: .bottomTrailing) {
                ZStack {
                    if let button = following.returnButton(finalCount: finalCount, isLive: isLive) {
                        returnToLive(button) {
                            app.lookup.dismissIfPresented()
                            following.returnToLive()
                            var jump = Transaction()
                            jump.disablesAnimations = true
                            withTransaction(jump) { proxy.scrollTo("live-end", anchor: .bottom) }
                        }
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .bottomTrailing).combined(with: .opacity))
                    }
                }
                .padding(16)
                .animation(.snappy(duration: 0.2), value: following.isFollowing)
            }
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

private struct ScrollSpot: Equatable {
    let offset: CGFloat
    let atBottom: Bool
}
