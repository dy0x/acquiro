import Observation

/// Loading the Bible into a `Reader`, and trying again after a failure.
///
/// `makeReader` runs only once the Bible has loaded, so a failed load makes no reader and its
/// reading contexts never read or write the stored places. Trying again runs the whole load
/// again, and a later success opens at the places that were stored.
@Observable @MainActor public final class ReaderLoad {
    public enum Phase {
        case loading
        case failed
        case ready(Reader)
    }

    public private(set) var phase = Phase.loading
    @ObservationIgnored private let texts: any BibleTexts
    @ObservationIgnored private var isLoading = false

    public init(texts: any BibleTexts) { self.texts = texts }

    public var reader: Reader? {
        guard case .ready(let reader) = phase else { return nil }
        return reader
    }

    /// Loads the Bible unless it is loaded or loading; after a failure, this is Try Again.
    /// Returns the reader `makeReader` made when this call loaded it, and nil otherwise.
    @discardableResult
    public func loadIfNeeded(_ makeReader: (Library) -> Reader) async -> Reader? {
        if case .ready = phase { return nil }
        guard !isLoading else { return nil }
        isLoading = true
        defer { isLoading = false }
        phase = .loading
        do {
            let reader = makeReader(try await Library.load(from: texts))
            phase = .ready(reader)
            return reader
        } catch {
            phase = .failed
            return nil
        }
    }
}
