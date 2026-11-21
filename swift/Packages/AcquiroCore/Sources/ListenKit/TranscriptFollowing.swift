/// Whether the live transcript follows the newest text. A port of Flutter's `TranscriptView`
/// following: a touch on a live list stops following and remembers how many final segments there
/// were, so "Return to live · N new" can say what arrived since. A finished session is never
/// followed or returned to.
public struct TranscriptFollowing: Equatable, Sendable {
    public private(set) var isFollowing = true
    private var finalCountWhenStopped = 0

    public init() {}

    public mutating func stop(finalCount: Int, isLive: Bool) {
        guard isLive, isFollowing else { return }
        isFollowing = false
        finalCountWhenStopped = finalCount
    }

    public mutating func returnToLive() {
        isFollowing = true
    }

    /// The button's title, or nil when there is no button.
    public func returnTitle(finalCount: Int, isLive: Bool) -> String? {
        guard isLive, !isFollowing else { return nil }
        let new = finalCount - finalCountWhenStopped
        return new > 0 ? "Return to live · \(new) new" : "Return to live"
    }
}
