public struct TranscriptFollowing: Equatable, Sendable {
    public struct ReturnButton: Equatable, Sendable {
        /// Shown beside a down arrow; nil when nothing new has arrived, so the button is the arrow alone.
        public let title: String?
        public let accessibilityLabel: String
    }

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

    /// The reader scrolled back to the newest text themselves.
    public mutating func reachedBottom(isLive: Bool) {
        if isLive { isFollowing = true }
    }

    public func returnButton(finalCount: Int, isLive: Bool) -> ReturnButton? {
        guard isLive, !isFollowing else { return nil }
        let new = finalCount - finalCountWhenStopped
        guard new > 0 else { return ReturnButton(title: nil, accessibilityLabel: "Return to live") }
        return ReturnButton(title: "\(new) new", accessibilityLabel: "Return to live, \(new) new \(new == 1 ? "line" : "lines")")
    }
}
