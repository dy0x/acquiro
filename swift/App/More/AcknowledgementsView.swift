import AboutKit
import SwiftUI

struct AcknowledgementsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let grouped = GroupedColors(theme: model.settings.theme)
        List {
            Section {
                Text("Acquiro is built on the shoulders of these open resources.")
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(grouped?.row)

            ForEach(Acknowledgement.all) { item in
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                            Text(item.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    } icon: {
                        Image(systemName: item.kind.symbol)
                    }
                    .accessibilityElement(children: .combine)
                    if let licence = item.licence { LicenceRow(licence: licence) }
                }
                .listRowBackground(grouped?.row)
            }
        }
        .id(model.settings.theme)
        .scrollContentBackground(grouped == nil ? .automatic : .hidden)
        .readableContentMargins()
        .background { grouped?.background.ignoresSafeArea() }
        .navigationTitle("Acknowledgements")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct LicenceRow: View {
    let licence: Licence

    var body: some View {
        if licence.bundledText != nil {
            NavigationLink(value: MoreRoute.licence(licence)) {
                LabeledContent("Licence", value: licence.name)
            }
        } else if let address = licence.url, let url = URL(string: address) {
            Link(destination: url) {
                LabeledContent("Licence") {
                    HStack(spacing: 4) {
                        Text(licence.name)
                        Image(systemName: "arrow.up.right").imageScale(.small)
                    }
                }
            }
            .foregroundStyle(.primary)
            .accessibilityHint("Opens the licence in Safari")
        } else {
            LabeledContent("Licence", value: licence.name)
        }
    }
}

private extension Acknowledgement.Kind {
    var symbol: String {
        switch self {
        case .bible: "book"
        case .dictionary: "character.book.closed"
        case .font: "textformat"
        }
    }
}
