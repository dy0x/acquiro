import DictionaryKit
import Observation

/// The segmentation one line of changing text shows, such as a transcript passage still being spoken.
/// Only the newest text's result is kept, so a slower request for earlier text cannot replace it.
@Observable @MainActor public final class LineSegmentation {
    private var shown: SegmentedText?
    @ObservationIgnored private var latest: String?

    public init() {}

    /// The words of `text`, once its segmentation has arrived.
    public func segmented(for text: LookupText) -> SegmentedText? {
        shown?.text == text.context ? shown : nil
    }

    /// Segments the line's current text, trying once more if it fails, since a final line's text
    /// never changes to start another attempt. A segmentation that fails twice leaves what is shown.
    public func update(_ text: LookupText, segment: (LookupText) async -> SegmentedText?) async {
        latest = text.context
        var result = await segment(text)
        if result == nil, latest == text.context { result = await segment(text) }
        guard let result, latest == text.context else { return }
        shown = result
    }
}
