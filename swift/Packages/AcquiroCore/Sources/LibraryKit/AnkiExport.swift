/// Saved words as an Anki CSV: one recognition card per word and pronunciation.
///
/// Columns are the key, the front and the back. The key is Anki's GUID column, so importing
/// a later export updates each card instead of adding a duplicate, and 行 xíng and 行 háng stay
/// separate cards. The directives are from Anki's text importer; AnkiMobile compatibility is
/// unclaimed until a real import on the device passes.
public enum AnkiExport {
    static let header = "#separator:comma\n#html:true\n#guid column:1\n#if matches:update current\n"

    /// The CSV text, encoded as UTF-8 when written. Nil when there are no saved words.
    public static func csv(_ words: [SavedWord]) -> String? {
        guard !words.isEmpty else { return nil }
        return words.reduce(into: header) { csv, word in
            csv += [word.id, html(word.word), back(word)].map(quoted).joined(separator: ",") + "\n"
        }
    }

    /// The pinyin, the meanings, and the first passage it was saved from with its source, one
    /// per line. Empty parts are left out.
    private static func back(_ word: SavedWord) -> String {
        let context = word.contexts.first
        let source = context?.reference?.chineseTitle ?? context?.transcriptLabel
        return [word.pinyin, word.definition.joined(separator: "; "), context?.text, source]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .map(html)
            .joined(separator: "<br>")
    }

    private static func html(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
    }

    private static func quoted(_ field: String) -> String { "\"\(field.replacing("\"", with: "\"\""))\"" }
}
