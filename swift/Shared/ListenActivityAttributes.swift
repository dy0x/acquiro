import ActivityKit
import Foundation
import ListenKit

/// The Live Activity for a Listen recording. Everything it shows is `ListenLiveActivity`, built
/// in ListenKit from the recording, so the app and the extension decode the same value.
struct ListenActivityAttributes: ActivityAttributes {
    typealias ContentState = ListenLiveActivity
}

/// The link the activity opens: the app's own URL scheme, which is `acquiro-dev` for Acquiro Dev.
enum ListenLink {
    static let host = "listen"

    static var url: URL? {
        guard let scheme = Bundle.main.object(forInfoDictionaryKey: "AcquiroURLScheme") as? String else { return nil }
        return URL(string: "\(scheme)://\(host)")
    }

    static func opensListen(_ url: URL) -> Bool {
        url.scheme == Self.url?.scheme && url.host == host
    }
}
