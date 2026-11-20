/// The app's own corrections to the dictionary's decompositions.
///
/// Make Me a Hanzi writes `？` for a part that has no Unicode character in its data. Some of
/// those parts do have one (有 is `⿸？月`, and the part is 𠂇, U+20087, the "left hand"
/// shared with 友, 右, 左 and 布). This table gives the decomposition for the characters
/// the Bible uses most, so the Characters section can show the part instead of a gap.
///
/// It is the app's own data, laid over the parsed dictionary by
/// `CharacterComponents/applying(_:)`. `dictionary.txt` itself is never edited: it ships
/// unmodified under the LGPL (see docs/licenses/character-component-overrides.md, which
/// lists every entry and why it is trusted).
///
/// Rules for adding an entry:
/// - Only where the dictionary record has a `？` today. An entry is ignored once the
///   dictionary stops having one, and a test fails so the entry gets deleted.
/// - Only where the standard decomposition is certain: Unicode's own IDS agrees, the stroke
///   count adds up, and the parts the dictionary does give are kept. Otherwise leave the
///   character unknown. Do not invent a part.
/// - Every part must be one the system CJK font draws (a test checks PingFang SC), or the
///   chip would show a code point.
public enum CharacterOverrides {
    public struct Entry: Sendable, Equatable {
        public let character: Unicode.Scalar
        /// An ideographic description sequence, validated by `CharacterParts`.
        public let ids: String

        public init(character: Unicode.Scalar, ids: String) {
            self.character = character
            self.ids = ids
        }
    }

    public static let all: [Entry] = table.map { Entry(character: $0.0.unicodeScalars.first!, ids: $0.1) }

    // The same order as the table in docs/licenses/character-component-overrides.md.
    private static let table: [(String, String)] = [
        ("有", "⿸𠂇月"),
        ("友", "⿸𠂇又"),
        ("右", "⿸𠂇口"),
        ("左", "⿸𠂇工"),
        ("布", "⿸𠂇巾"),
        ("灰", "⿸𠂇火"),
        ("自", "⿱丿目"),
        ("白", "⿻丿日"),
        ("用", "⿵冂⿻二丨"),
        ("向", "⿵⿱丿冂口"),
        ("归", "⿰⿰丨丿彐"),
        ("门", "⿰⿱丶丨𠃌"),
        ("万", "⿱一⿰丿𠃌"),
        ("力", "⿻丿𠃌"),
        ("刀", "⿹𠃌丿"),
        ("习", "⿹𠃌冫"),
        ("司", "⿹𠃌⿱一口"),
        ("方", "⿱亠⿰丿𠃌"),
        ("幻", "⿰幺𠃌"),
        ("永", "⿱丶水"),
        ("士", "⿱十一"),
        ("往", "⿰彳⿱丶王"),
        ("击", "⿱⿻二丨凵"),
        ("乃", "⿹𠄎丿"),
        ("衣", "⿱亠𧘇"),
        ("农", "⿻冖𧘇"),
        ("断", "⿰⿺𠃊米斤"),
        ("继", "⿰纟⿺𠃊米"),
        ("亡", "⿱亠𠃊"),
        ("族", "⿰方⿱𠂉矢"),
        ("每", "⿱𠂉母"),
        ("伤", "⿰亻⿱𠂉力"),
        ("饰", "⿰饣⿱𠂉巾"),
        ("旌", "⿰方⿱𠂉生"),
        ("旗", "⿰方⿱𠂉其"),
        ("旒", "⿰方⿱𠂉㐬"),
        ("旋", "⿰方⿱𠂉疋"),
        ("译", "⿰讠⿱又⿻二丨"),
        ("释", "⿰釆⿱又⿻二丨"),
        ("择", "⿰扌⿱又⿻二丨"),
        ("驿", "⿰马⿱又⿻二丨"),
        ("奏", "⿱𡗗天"),
        ("春", "⿱𡗗日"),
        ("秦", "⿱𡗗禾"),
        ("散", "⿰⿱龷⺼攵"),
        ("黄", "⿱龷⿱由八"),
        ("单", "⿱丷⿻甲一"),
        ("鬼", "⿸甶⿺乚厶"),
        ("番", "⿱⿱丿米田"),
        ("哉", "⿹𢦏口"),
        ("姊", "⿰女𠂔"),
        ("卯", "⿰𠂎卩"),
        ("齐", "⿱文⿰丿丨"),
        ("节", "⿱艹⿱𠃌丨"),
        ("足", "⿱口龰"),
        ("介", "⿱人⿰丿丨"),
        ("扁", "⿸户册"),
        ("曷", "⿱日匃"),
        ("先", "⿱⿰丿土儿"),
        ("於", "⿰方仒"),
        ("羊", "⿱丷⿻三丨"),
    ]
}
