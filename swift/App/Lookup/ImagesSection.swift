import AIKit
import ImageSearchKit
import LookupKit
import SwiftUI

/// The Images section: pictures for the selected word in its verse or passage. Apple's
/// on-device model turns the word and its context into a short English search, which goes to
/// Bing, then Wikipedia and Wikimedia Commons (`ImageLookup`). Two columns of pictures, each
/// with the site it is from; a tap opens it larger, with View source. Flutter's
/// `_ImagesContent`, with the site under each picture instead of the page title over it
/// (Bing's titles are mostly page headlines), and a line saying what was searched.
///
/// Like the AI section, the lookup runs in a task tied to the word, so another word, leaving
/// the section or closing the sheet cancels it, and a late answer never shows.
struct ImagesSection: View {
    let selection: WordSelection
    let lookup: LookupModel
    @Environment(\.readerColors) private var colors
    /// A new value per section shown and per Retry, as `AISection` does. Planned queries and
    /// search results are kept, so coming back costs nothing.
    @State private var attempt = UUID()
    @State private var viewing: ImageResult?

    private struct Run: Equatable {
        let selection: AISelection
        let attempt: UUID
    }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let request = AISelection(imagesOf: selection)
        VStack(alignment: .leading, spacing: 12) {
            switch lookup.images.phase(for: request) {
            case .loading:
                loading
            case .done(.images(let results, let query)):
                caption(for: query)
                grid(results)
                Text("Pictures belong to their sites. Open one and tap View source to see its page and licence.")
                    .font(.footnote)
                    .foregroundStyle(colors.muted)
                    .padding(.top, 4)
            case .done(let outcome):
                problem(outcome)
            }
        }
        .task(id: Run(selection: request, attempt: attempt)) { await lookup.images.run(request, attempt: attempt) }
        .sheet(item: $viewing) { result in
            ImageViewer(result: result)
                .sheetAppearance()
        }
    }

    // MARK: States

    /// Tiles where the pictures will be, so the section does not jump when they arrive.
    private var loading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Finding pictures…")
                .font(.footnote)
                .foregroundStyle(colors.muted)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 6) {
                        tileShape.fill(placeholder)
                            .aspectRatio(1, contentMode: .fit)
                        Capsule().fill(placeholder).frame(width: 72, height: 10)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Finding pictures")
    }

    /// What was searched, so a reader can judge the pictures against it.
    private func caption(for query: ImageSearchQuery) -> some View {
        let text = switch query.kind {
        case .planned: "Pictures for “\(query.text)”"
        case .dictionary: "Pictures for “\(query.text)”, from the dictionary meaning"
        }
        return Text(text)
            .font(.footnote)
            .foregroundStyle(colors.muted)
    }

    private func grid(_ results: [ImageResult]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
            ForEach(results) { result in
                Button { viewing = result } label: { tile(result) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(result.title)
                    .accessibilityValue("From \(result.sourceHost)")
                    .accessibilityHint("Opens the picture larger")
                    .accessibilityAddTraits([.isButton, .isImage])
            }
        }
    }

    private func tile(_ result: ImageResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    RemoteImage(url: result.thumbnailURL, maxPixel: 600) { phase in
                        switch phase {
                        case .loading:
                            placeholder
                        case .loaded(let image):
                            Image(uiImage: image).resizable().scaledToFill()
                        case .failed:
                            ZStack {
                                placeholder
                                Image(systemName: "photo")
                                    .font(.title2)
                                    .foregroundStyle(colors.muted)
                            }
                        }
                    }
                }
                .clipShape(tileShape)
                .contentShape(tileShape)
            Text(result.sourceHost)
                .font(.caption)
                .foregroundStyle(colors.muted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    /// No pictures: why, and Retry when asking again could help. Laid out as the AI section's
    /// problem view.
    private func problem(_ outcome: ImageLookupOutcome) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol(for: outcome))
                .font(.title2)
                .foregroundStyle(colors.muted)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(outcome.title)
                    .font(.headline)
                Text(outcome.message)
                    .font(.callout)
                    .foregroundStyle(colors.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if outcome.canRetry {
                Button("Retry") { attempt = UUID() }
                    .buttonStyle(.bordered)
                    .tint(colors.accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private func symbol(for outcome: ImageLookupOutcome) -> String {
        switch outcome {
        case .failed(.offline): "wifi.slash"
        case .failed: "exclamationmark.circle"
        default: "photo.on.rectangle"
        }
    }

    private var tileShape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }
    private var placeholder: Color { colors.border.opacity(0.35) }
}

/// One picture, large: pinch or double-tap to zoom, the title, where it is from, and View
/// source, which opens the page it is on in the app's Safari sheet.
private struct ImageViewer: View {
    let result: ImageResult
    @Environment(\.dismiss) private var dismiss
    @Environment(\.readerColors) private var colors
    @State private var page: BrowserPage?

    var body: some View {
        NavigationStack {
            RemoteImage(url: result.imageURL, maxPixel: 2400) { phase in
                switch phase {
                case .loading:
                    // The thumbnail is usually in memory already; show it while the full picture loads.
                    RemoteImage(url: result.thumbnailURL, maxPixel: 600) { thumbnail in
                        if case .loaded(let image) = thumbnail {
                            ZoomableImage(image: image, label: result.title)
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .accessibilityLabel("Loading picture")
                        }
                    }
                case .loaded(let image):
                    ZoomableImage(image: image, label: result.title)
                case .failed:
                    VStack(spacing: 0) {
                        RemoteImage(url: result.thumbnailURL, maxPixel: 600) { thumbnail in
                            if case .loaded(let image) = thumbnail {
                                ZoomableImage(image: image, label: result.title)
                            }
                        }
                        FailedPicture()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.background)
            .navigationTitle(result.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { source }
        }
        .safariSheet($page)
    }

    private var source: some View {
        VStack(spacing: 10) {
            Text("From \(result.sourceHost) · via \(result.provider.displayName)")
                .font(.footnote)
                .foregroundStyle(colors.muted)
                .multilineTextAlignment(.center)
            Button {
                page = BrowserPage(url: result.sourceURL)
            } label: {
                Label("View source", systemImage: "arrow.up.right.square")
                    .frame(minHeight: 32)
            }
            .buttonStyle(.bordered)
            .tint(colors.accent)
            .accessibilityHint("Opens the page this picture is on in a Safari window over Acquiro")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(colors.background)
    }
}

/// The full picture could not be loaded from its site: say so, with Retry. View source below
/// still opens its page.
private struct FailedPicture: View {
    @Environment(\.readerColors) private var colors
    @Environment(\.retryRemoteImage) private var retry

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo")
                .font(.title2)
                .foregroundStyle(colors.muted)
                .accessibilityHidden(true)
            Text("The full-size picture could not be loaded from its site.")
                .font(.callout)
                .foregroundStyle(colors.muted)
                .multilineTextAlignment(.center)
            Button("Retry") { retry() }
                .buttonStyle(.bordered)
                .tint(colors.accent)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
