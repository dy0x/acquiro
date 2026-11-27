/// Whether the live transcript keeps the newest text in view, and when the reader's own scrolling or the word sheet
/// stops and resumes that. The view reports what it sees as events and carries out the effect each one returns.
///
/// Only the reader's own scroll stops or resumes following. A drag up off the bottom stops it at once. After the
/// finger lifts, a fling's bounce moves up too, and new text can land mid-bounce, so a scroll that coasted is judged
/// when it comes to rest: above where the gesture began stops following. New text does not move the view while the
/// reader scrolls; following catches up when the scroll rests.
public struct TranscriptFollowing: Equatable, Sendable {
    public enum ScrollPhase: Equatable, Sendable {
        case idle
        /// The reader's finger is moving the view.
        case dragging
        /// The view coasts after the finger lifted.
        case coasting
        /// A touch that has not moved the view yet, or a scroll the app started.
        case other

        var isReaderScroll: Bool { self == .dragging || self == .coasting }
    }

    /// Where the view sits, from the scroll geometry.
    public struct Spot: Equatable, Sendable {
        /// How far above the end still counts as the bottom. Following parks the newest text about 20pt above the end
        /// (the list's padding), so this leaves roughly a 24pt nudge before following stops.
        static let bottomTolerance = 44.0

        let offset: Double
        let atBottom: Bool

        /// `visibleBottom` is the bottom of the visible rect less the bottom content inset.
        public init(offset: Double, visibleBottom: Double, contentHeight: Double) {
            self.offset = offset
            atBottom = visibleBottom >= contentHeight - Self.bottomTolerance
        }

        init(offset: Double, atBottom: Bool) {
            self.offset = offset
            self.atBottom = atBottom
        }
    }

    /// What the transcript is when an event arrives.
    public struct Context: Equatable, Sendable {
        public let finalCount: Int
        public let isLive: Bool
        /// A word sheet for a transcript passage is open.
        public let lookupOpen: Bool

        public init(finalCount: Int, isLive: Bool, lookupOpen: Bool) {
            self.finalCount = finalCount
            self.isLive = isLive
            self.lookupOpen = lookupOpen
        }
    }

    public enum Event: Equatable, Sendable {
        case scrollPhaseChanged(ScrollPhase)
        case scrolled(Spot)
        case segmentsChanged
        /// The word sheet opened or closed; `Context.lookupOpen` says which.
        case lookupPresentedChanged
        case returnToLiveTapped
    }

    public enum Effect: Equatable, Sendable {
        /// Bring the newest text into view.
        case scrollToEnd
        /// Close the word sheet and jump to the newest text without animating.
        case dismissLookupAndJumpToEnd
    }

    public struct ReturnButton: Equatable, Sendable {
        /// Shown beside a down arrow; nil when nothing new has arrived, so the button is the arrow alone.
        public let title: String?
        public let accessibilityLabel: String
    }

    public private(set) var isFollowing = true
    private var finalCountWhenStopped = 0
    private var phase = ScrollPhase.idle
    private var spot = Spot(offset: 0, atBottom: true)
    private var gestureStart = 0.0

    public init() {}

    public mutating func handle(_ event: Event, in context: Context) -> Effect? {
        switch event {
        case .scrollPhaseChanged(let new):
            let old = phase
            phase = new
            if new == .dragging, old != .coasting { gestureStart = spot.offset }
            guard new == .idle, old.isReaderScroll else { return nil }
            if spot.atBottom {
                if !context.lookupOpen { reachedBottom(context) }
                // Lines that arrived during the scroll were held back; catch up to them.
                return context.isLive && isFollowing ? .scrollToEnd : nil
            }
            if spot.offset < gestureStart { stop(context) }
        case .scrolled(let new):
            let old = spot
            spot = new
            guard phase.isReaderScroll else { return nil }
            if new.atBottom {
                if !context.lookupOpen { reachedBottom(context) }
            } else if phase == .dragging, new.offset < old.offset {
                stop(context)
            }
        case .segmentsChanged:
            return context.isLive && isFollowing && !phase.isReaderScroll ? .scrollToEnd : nil
        case .lookupPresentedChanged:
            if context.lookupOpen { stop(context) }
        case .returnToLiveTapped:
            isFollowing = true
            return .dismissLookupAndJumpToEnd
        }
        return nil
    }

    public func returnButton(in context: Context) -> ReturnButton? {
        guard context.isLive, !isFollowing else { return nil }
        let new = context.finalCount - finalCountWhenStopped
        guard new > 0 else { return ReturnButton(title: nil, accessibilityLabel: "Return to live") }
        return ReturnButton(title: "\(new) new", accessibilityLabel: "Return to live, \(new) new \(new == 1 ? "line" : "lines")")
    }

    private mutating func stop(_ context: Context) {
        guard context.isLive, isFollowing else { return }
        isFollowing = false
        finalCountWhenStopped = context.finalCount
    }

    /// The reader scrolled back to the newest text themselves.
    private mutating func reachedBottom(_ context: Context) {
        if context.isLive { isFollowing = true }
    }
}
