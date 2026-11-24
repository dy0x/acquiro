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

    public func returnTitle(finalCount: Int, isLive: Bool) -> String? {
        guard isLive, !isFollowing else { return nil }
        let new = finalCount - finalCountWhenStopped
        return new > 0 ? "Return to live · \(new) new" : "Return to live"
    }
}
