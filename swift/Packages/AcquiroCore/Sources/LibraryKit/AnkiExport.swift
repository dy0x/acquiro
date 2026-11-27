/// Saved words as an Anki CSV: one recognition card per word and pronunciation.
///
/// Desktop Anki's import lets the reader map the named columns to any note type's fields:
/// a Basic card takes Word and Back by name; a custom note type can take Pinyin, Meaning,
/// Passage and Reference separately. Key is Anki's GUID column, so importing a later export
/// updates each card instead of adding a duplicate, and 行 xíng and 行 háng stay separate. It
/// comes last because Anki puts an unmatched first field in column 1. The directives are from
/// Anki's text importer; AnkiMobile compatibility is unclaimed until a real import passes.
public enum AnkiExport {
    static let header = """
        #separator:comma
        #html:true
        #columns:Word,Back,Pinyin,Meaning,Passage,Reference,Key
        #guid column:7
        #if matches:update current

        """

    /// The CSV text, encoded as UTF-8 when written. Nil when there are no words.
    public static func csv(_ words: [SavedWord]) -> String? {
        guard !words.isEmpty else { return nil }
        return words.reduce(into: header) { csv, word in
            let context = word.contexts.first
            let pinyin = html(word.pinyin)
            let meaning = html(word.definition.joined(separator: "; "))
            let passage = html(context?.text ?? "")
            let reference = html(context?.reference?.chineseTitle ?? context?.transcriptLabel ?? "")
            let back = [pinyin, meaning, passage, reference].filter { !$0.isEmpty }.joined(separator: "<br>")
            csv += [html(word.word), back, pinyin, meaning, passage, reference, word.id]
                .map(quoted).joined(separator: ",") + "\n"
        }
    }

    private static func html(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
    }

    private static func quoted(_ field: String) -> String { "\"\(field.replacing("\"", with: "\"\""))\"" }
}
