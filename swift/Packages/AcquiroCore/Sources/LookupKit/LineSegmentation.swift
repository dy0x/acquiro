import DictionaryKit
import Observation

/// The segmentation one line of changing text shows, such as a transcript passage still being spoken.
/// Only the newest text's result is kept, so a slower request for earlier text cannot replace it.
@Observable @MainActor public final class LineSegmentation {
    private var shown: SegmentedText?
    @ObservationIgnored private var latest: String?

    public init() {}

    /// The words of `text`, once its segmentation has arrived.
    public func segmented(for text: String) -> SegmentedText? {
        shown?.text == text ? shown : nil
    }

    /// Segments the line's current text. A failed segmentation leaves what is shown.
    public func update(_ text: LookupText, segment: (LookupText) async -> SegmentedText?) async {
        latest = text.context
        guard let result = await segment(text), latest == text.context, result.text == text.context else { return }
        shown = result
    }
}
