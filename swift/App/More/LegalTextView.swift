import AboutKit
import SwiftUI

/// A bundled plain-text document, selectable, in the system text styles so it follows
/// Dynamic Type. The privacy policy and the font licence use it.
struct LegalTextView: View {
    enum Kind { case policy, licence }

    let title: String
    let resource: BundledText
    let kind: Kind
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @State private var document: LegalDocument?
    @State private var failed = false

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        ScrollView {
            if let document {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, block in
                        BlockView(block: block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .textSelection(.enabled)
            } else if failed {
                ContentUnavailableView("Could not open \(title)", systemImage: "doc.questionmark",
                                       description: Text("The text bundled with the app could not be read."))
            }
        }
        .background { (grouped?.row ?? colors.background).ignoresSafeArea() }
        .navigationTitle(title)
        .toolbarTitleDisplayMode(.inline)
        .task {
            guard document == nil else { return }
            guard let url = Bundle.main.url(forResource: resource.name, withExtension: resource.fileExtension, subdirectory: resource.subdirectory),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { failed = true; return }
            document = kind == .policy ? LegalDocument(policy: text) : LegalDocument(licence: text)
        }
    }
}

private struct BlockView: View {
    let block: LegalDocument.Block

    var body: some View {
        switch block {
        case .title(let text):
            Text(text).font(.title2.weight(.semibold)).padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
        case .note(let text):
            Text(text).font(.subheadline).foregroundStyle(.secondary).padding(.bottom, 20)
        case .heading(let text):
            Text(text).font(.headline).padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(text).font(.body).lineSpacing(3).padding(.bottom, 20)
        }
    }
}
