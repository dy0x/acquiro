import SafariServices
import SwiftUI
import UIKit

struct BrowserPage: Identifiable {
    let id = UUID()
    let url: URL
}

extension View {
    /// A plain `.sheet`, not `.fullScreenCover`, on purpose. A page sheet leaves the sheet
    /// below it in the view hierarchy, so nothing under it sees `onDisappear` (which would
    /// stop the word's audio and cancel running `.task`s); a full-screen cover takes the
    /// presenter's view out of the window and does.
    func safariSheet(_ page: Binding<BrowserPage?>) -> some View {
        sheet(item: page) { page in
            SafariView(url: page.url)
                .ignoresSafeArea()
                .sheetAppearance()
        }
    }
}

/// `SFSafariViewController` for a page of `url`. The caller must have checked
/// `ExternalSourceLink.opensInApp(url)`: the controller raises an exception for any address
/// that is not `http` or `https`.
///
/// It is not tinted. `preferredBarTintColor` and `preferredControlTintColor` are deprecated
/// in iOS 26 because tinting the bars fights the system's Liquid Glass, and a bar painted
/// in a Sepia or accent colour could only lose contrast against Safari's own page chrome.
private struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let configuration = SFSafariViewController.Configuration()
        configuration.entersReaderIfAvailable = false
        configuration.barCollapsingEnabled = true
        let controller = SFSafariViewController(url: url, configuration: configuration)
        controller.dismissButtonStyle = .done
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
