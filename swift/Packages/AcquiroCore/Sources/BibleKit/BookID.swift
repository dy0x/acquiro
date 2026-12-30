/// The 66-book canon in the same order and spelling as the Flutter reference, with the
/// Deuterocanon between the testaments in KJV 1611 order.
public enum BookID: String, CaseIterable, Sendable {
    case gen = "Gen"
    case exod = "Exod"
    case lev = "Lev"
    case num = "Num"
    case deut = "Deut"
    case josh = "Josh"
    case judg = "Judg"
    case ruth = "Ruth"
    case book1Sam = "1Sam"
    case book2Sam = "2Sam"
    case book1Kgs = "1Kgs"
    case book2Kgs = "2Kgs"
    case book1Chr = "1Chr"
    case book2Chr = "2Chr"
    case ezra = "Ezra"
    case neh = "Neh"
    case esth = "Esth"
    case job = "Job"
    case ps = "Ps"
    case prov = "Prov"
    case eccl = "Eccl"
    case song = "Song"
    case isa = "Isa"
    case jer = "Jer"
    case lam = "Lam"
    case ezek = "Ezek"
    case dan = "Dan"
    case hos = "Hos"
    case joel = "Joel"
    case amos = "Amos"
    case obad = "Obad"
    case jonah = "Jonah"
    case mic = "Mic"
    case nah = "Nah"
    case hab = "Hab"
    case zeph = "Zeph"
    case hag = "Hag"
    case zech = "Zech"
    case mal = "Mal"
    case book1Esd = "1Esd"
    case book2Esd = "2Esd"
    case tob = "Tob"
    case jdt = "Jdt"
    case addEsth = "AddEsth"
    case wis = "Wis"
    case sir = "Sir"
    case bar = "Bar"
    case sgThree = "SgThree"
    case sus = "Sus"
    case bel = "Bel"
    case prMan = "PrMan"
    case book1Macc = "1Macc"
    case book2Macc = "2Macc"
    case matt = "Matt"
    case mark = "Mark"
    case luke = "Luke"
    case john = "John"
    case acts = "Acts"
    case rom = "Rom"
    case book1Cor = "1Cor"
    case book2Cor = "2Cor"
    case gal = "Gal"
    case eph = "Eph"
    case phil = "Phil"
    case col = "Col"
    case book1Thess = "1Thess"
    case book2Thess = "2Thess"
    case book1Tim = "1Tim"
    case book2Tim = "2Tim"
    case titus = "Titus"
    case phlm = "Phlm"
    case heb = "Heb"
    case jas = "Jas"
    case book1Pet = "1Pet"
    case book2Pet = "2Pet"
    case book1John = "1John"
    case book2John = "2John"
    case book3John = "3John"
    case jude = "Jude"
    case rev = "Rev"

    public var metadata: BookMetadata { Self.metadataTable[Self.allCases.firstIndex(of: self)!] }

    /// Whether the book is in the Deuterocanon.
    public var isDeuterocanon: Bool { metadata.group == .deuterocanon }
    private static let metadataTable: [BookMetadata] = [
        BookMetadata(vplCode: "GEN", chineseShortName: "创", chineseName: "创世记", englishName: "Genesis", latinName: "Genesis", greekName: "Γένεσις", group: .oldTestament),
        BookMetadata(vplCode: "EXO", chineseShortName: "出", chineseName: "出埃及记", englishName: "Exodus", latinName: "Exodus", greekName: "Ἔξοδος", group: .oldTestament),
        BookMetadata(vplCode: "LEV", chineseShortName: "利", chineseName: "利未记", englishName: "Leviticus", latinName: "Leviticus", greekName: "Λευιτικόν", group: .oldTestament),
        BookMetadata(vplCode: "NUM", chineseShortName: "民", chineseName: "民数记", englishName: "Numbers", latinName: "Numeri", greekName: "Ἀριθμοί", group: .oldTestament),
        BookMetadata(vplCode: "DEU", chineseShortName: "申", chineseName: "申命记", englishName: "Deuteronomy", latinName: "Deuteronomium", greekName: "Δευτερονόμιον", group: .oldTestament),
        BookMetadata(vplCode: "JOS", chineseShortName: "书", chineseName: "约书亚记", englishName: "Joshua", latinName: "Iosue", greekName: "Ἰησοῦς", group: .oldTestament),
        BookMetadata(vplCode: "JDG", chineseShortName: "士", chineseName: "士师记", englishName: "Judges", latinName: "Iudicum", greekName: "Κριταί", group: .oldTestament),
        BookMetadata(vplCode: "RUT", chineseShortName: "得", chineseName: "路得记", englishName: "Ruth", latinName: "Ruth", greekName: "Ῥούθ", group: .oldTestament),
        BookMetadata(vplCode: "1SA", chineseShortName: "撒上", chineseName: "撒母耳记上", englishName: "1 Samuel", latinName: "I Samuelis", greekName: "Αʹ Βασιλειῶν", group: .oldTestament),
        BookMetadata(vplCode: "2SA", chineseShortName: "撒下", chineseName: "撒母耳记下", englishName: "2 Samuel", latinName: "II Samuelis", greekName: "Βʹ Βασιλειῶν", group: .oldTestament),
        BookMetadata(vplCode: "1KI", chineseShortName: "王上", chineseName: "列王纪上", englishName: "1 Kings", latinName: "I Regum", greekName: "Γʹ Βασιλειῶν", group: .oldTestament),
        BookMetadata(vplCode: "2KI", chineseShortName: "王下", chineseName: "列王纪下", englishName: "2 Kings", latinName: "II Regum", greekName: "Δʹ Βασιλειῶν", group: .oldTestament),
        BookMetadata(vplCode: "1CH", chineseShortName: "代上", chineseName: "历代志上", englishName: "1 Chronicles", latinName: "I Paralipomenon", greekName: "Αʹ Παραλειπομένων", group: .oldTestament),
        BookMetadata(vplCode: "2CH", chineseShortName: "代下", chineseName: "历代志下", englishName: "2 Chronicles", latinName: "II Paralipomenon", greekName: "Βʹ Παραλειπομένων", group: .oldTestament),
        BookMetadata(vplCode: "EZR", chineseShortName: "拉", chineseName: "以斯拉记", englishName: "Ezra", latinName: "Esdrae", greekName: "Ἔσδρας", group: .oldTestament),
        BookMetadata(vplCode: "NEH", chineseShortName: "尼", chineseName: "尼希米记", englishName: "Nehemiah", latinName: "Nehemiae", greekName: "Νεεμίας", group: .oldTestament),
        BookMetadata(vplCode: "EST", chineseShortName: "斯", chineseName: "以斯帖记", englishName: "Esther", latinName: "Esther", greekName: "Ἐσθήρ", group: .oldTestament),
        BookMetadata(vplCode: "JOB", chineseShortName: "伯", chineseName: "约伯记", englishName: "Job", latinName: "Iob", greekName: "Ἰώβ", group: .oldTestament),
        BookMetadata(vplCode: "PSA", chineseShortName: "诗", chineseName: "诗篇", englishName: "Psalms", latinName: "Psalmi", greekName: "Ψαλμοί", group: .oldTestament),
        BookMetadata(vplCode: "PRO", chineseShortName: "箴", chineseName: "箴言", englishName: "Proverbs", latinName: "Proverbia", greekName: "Παροιμίαι", group: .oldTestament),
        BookMetadata(vplCode: "ECC", chineseShortName: "传", chineseName: "传道书", englishName: "Ecclesiastes", latinName: "Ecclesiastes", greekName: "Ἐκκλησιαστής", group: .oldTestament),
        BookMetadata(vplCode: "SNG", chineseShortName: "歌", chineseName: "雅歌", englishName: "Song of Solomon", latinName: "Canticum Canticorum", greekName: "ᾎσμα ᾈσμάτων", group: .oldTestament),
        BookMetadata(vplCode: "ISA", chineseShortName: "赛", chineseName: "以赛亚书", englishName: "Isaiah", latinName: "Isaias", greekName: "Ἠσαΐας", group: .oldTestament),
        BookMetadata(vplCode: "JER", chineseShortName: "耶", chineseName: "耶利米书", englishName: "Jeremiah", latinName: "Ieremias", greekName: "Ἱερεμίας", group: .oldTestament),
        BookMetadata(vplCode: "LAM", chineseShortName: "哀", chineseName: "耶利米哀歌", englishName: "Lamentations", latinName: "Lamentationes", greekName: "Θρῆνοι", group: .oldTestament),
        BookMetadata(vplCode: "EZK", chineseShortName: "结", chineseName: "以西结书", englishName: "Ezekiel", latinName: "Ezechiel", greekName: "Ἰεζεκιήλ", group: .oldTestament),
        BookMetadata(vplCode: "DAN", chineseShortName: "但", chineseName: "但以理书", englishName: "Daniel", latinName: "Daniel", greekName: "Δανιήλ", group: .oldTestament),
        BookMetadata(vplCode: "HOS", chineseShortName: "何", chineseName: "何西阿书", englishName: "Hosea", latinName: "Osee", greekName: "Ὡσηέ", group: .oldTestament),
        BookMetadata(vplCode: "JOL", chineseShortName: "珥", chineseName: "约珥书", englishName: "Joel", latinName: "Ioel", greekName: "Ἰωήλ", group: .oldTestament),
        BookMetadata(vplCode: "AMO", chineseShortName: "摩", chineseName: "阿摩司书", englishName: "Amos", latinName: "Amos", greekName: "Ἀμώς", group: .oldTestament),
        BookMetadata(vplCode: "OBA", chineseShortName: "俄", chineseName: "俄巴底亚书", englishName: "Obadiah", latinName: "Abdias", greekName: "Ἀβδιού", group: .oldTestament),
        BookMetadata(vplCode: "JON", chineseShortName: "拿", chineseName: "约拿书", englishName: "Jonah", latinName: "Ionas", greekName: "Ἰωνᾶς", group: .oldTestament),
        BookMetadata(vplCode: "MIC", chineseShortName: "弥", chineseName: "弥迦书", englishName: "Micah", latinName: "Michaeas", greekName: "Μιχαίας", group: .oldTestament),
        BookMetadata(vplCode: "NAM", chineseShortName: "鸿", chineseName: "那鸿书", englishName: "Nahum", latinName: "Nahum", greekName: "Ναούμ", group: .oldTestament),
        BookMetadata(vplCode: "HAB", chineseShortName: "哈", chineseName: "哈巴谷书", englishName: "Habakkuk", latinName: "Habacuc", greekName: "Ἀμβακούμ", group: .oldTestament),
        BookMetadata(vplCode: "ZEP", chineseShortName: "番", chineseName: "西番雅书", englishName: "Zephaniah", latinName: "Sophonias", greekName: "Σοφονίας", group: .oldTestament),
        BookMetadata(vplCode: "HAG", chineseShortName: "该", chineseName: "哈该书", englishName: "Haggai", latinName: "Aggaeus", greekName: "Ἀγγαῖος", group: .oldTestament),
        BookMetadata(vplCode: "ZEC", chineseShortName: "亚", chineseName: "撒迦利亚书", englishName: "Zechariah", latinName: "Zacharias", greekName: "Ζαχαρίας", group: .oldTestament),
        BookMetadata(vplCode: "MAL", chineseShortName: "玛", chineseName: "玛拉基书", englishName: "Malachi", latinName: "Malachias", greekName: "Μαλαχίας", group: .oldTestament),
        BookMetadata(vplCode: "1ES", chineseShortName: "拉上", chineseName: "以斯拉续编上卷", englishName: "1 Esdras", latinName: "III Esdrae", greekName: "Αʹ Ἔσδρας", group: .deuterocanon),
        BookMetadata(vplCode: "2ES", chineseShortName: "拉下", chineseName: "以斯拉续编下卷", englishName: "2 Esdras", latinName: "IV Esdrae", greekName: "Δʹ Ἔσδρας", group: .deuterocanon),
        BookMetadata(vplCode: "TOB", chineseShortName: "比", chineseName: "多比传", englishName: "Tobit", latinName: "Tobiae", greekName: "Τωβίτ", group: .deuterocanon),
        BookMetadata(vplCode: "JDT", chineseShortName: "滴", chineseName: "犹滴传", englishName: "Judith", latinName: "Iudith", greekName: "Ἰουδίθ", group: .deuterocanon),
        BookMetadata(vplCode: "ESG", chineseShortName: "斯补", chineseName: "以斯帖补编", englishName: "Rest of Esther", latinName: "Additamenta Esther", greekName: "Προσθῆκαι Ἐσθήρ", group: .deuterocanon),
        BookMetadata(vplCode: "WIS", chineseShortName: "所", chineseName: "所罗门智训", englishName: "Wisdom", latinName: "Sapientia", greekName: "Σοφία Σαλωμῶνος", group: .deuterocanon),
        BookMetadata(vplCode: "SIR", chineseShortName: "便", chineseName: "便西拉智训", englishName: "Sirach", latinName: "Ecclesiasticus", greekName: "Σοφία Σιράχ", group: .deuterocanon),
        BookMetadata(vplCode: "BAR", chineseShortName: "巴", chineseName: "巴录书", englishName: "Baruch", latinName: "Baruch", greekName: "Βαρούχ", group: .deuterocanon),
        BookMetadata(vplCode: "S3Y", chineseShortName: "童", chineseName: "三童歌", englishName: "Song of the Three Children", latinName: "Canticum trium puerorum", greekName: "Ὕμνος τῶν τριῶν παίδων", group: .deuterocanon),
        BookMetadata(vplCode: "SUS", chineseShortName: "苏", chineseName: "苏撒拿传", englishName: "Susanna", latinName: "Susanna", greekName: "Σουσάννα", group: .deuterocanon),
        BookMetadata(vplCode: "BEL", chineseShortName: "勒", chineseName: "彼勒与大龙", englishName: "Bel and the Dragon", latinName: "Bel et draco", greekName: "Βὴλ καὶ Δράκων", group: .deuterocanon),
        BookMetadata(vplCode: "PRM", chineseShortName: "祷", chineseName: "玛拿西祷言", englishName: "Prayer of Manasses", latinName: "Oratio Manasse", greekName: "Προσευχὴ Μανασσῆ", group: .deuterocanon),
        BookMetadata(vplCode: "1MA", chineseShortName: "马一", chineseName: "玛喀比传上卷", englishName: "1 Maccabees", latinName: "I Machabaeorum", greekName: "Αʹ Μακκαβαίων", group: .deuterocanon),
        BookMetadata(vplCode: "2MA", chineseShortName: "马二", chineseName: "玛喀比传下卷", englishName: "2 Maccabees", latinName: "II Machabaeorum", greekName: "Βʹ Μακκαβαίων", group: .deuterocanon),
        BookMetadata(vplCode: "MAT", chineseShortName: "太", chineseName: "马太福音", englishName: "Matthew", latinName: "Matthaeus", greekName: "Κατὰ Ματθαῖον", group: .newTestament),
        BookMetadata(vplCode: "MRK", chineseShortName: "可", chineseName: "马可福音", englishName: "Mark", latinName: "Marcus", greekName: "Κατὰ Μᾶρκον", group: .newTestament),
        BookMetadata(vplCode: "LUK", chineseShortName: "路", chineseName: "路加福音", englishName: "Luke", latinName: "Lucas", greekName: "Κατὰ Λουκᾶν", group: .newTestament),
        BookMetadata(vplCode: "JHN", chineseShortName: "约", chineseName: "约翰福音", englishName: "John", latinName: "Ioannes", greekName: "Κατὰ Ἰωάννην", group: .newTestament),
        BookMetadata(vplCode: "ACT", chineseShortName: "徒", chineseName: "使徒行传", englishName: "Acts", latinName: "Actus", greekName: "Πράξεις", group: .newTestament),
        BookMetadata(vplCode: "ROM", chineseShortName: "罗", chineseName: "罗马书", englishName: "Romans", latinName: "Romani", greekName: "Πρὸς Ῥωμαίους", group: .newTestament),
        BookMetadata(vplCode: "1CO", chineseShortName: "林前", chineseName: "哥林多前书", englishName: "1 Corinthians", latinName: "I Corinthii", greekName: "Αʹ Κορινθίους", group: .newTestament),
        BookMetadata(vplCode: "2CO", chineseShortName: "林后", chineseName: "哥林多后书", englishName: "2 Corinthians", latinName: "II Corinthii", greekName: "Βʹ Κορινθίους", group: .newTestament),
        BookMetadata(vplCode: "GAL", chineseShortName: "加", chineseName: "加拉太书", englishName: "Galatians", latinName: "Galatae", greekName: "Πρὸς Γαλάτας", group: .newTestament),
        BookMetadata(vplCode: "EPH", chineseShortName: "弗", chineseName: "以弗所书", englishName: "Ephesians", latinName: "Ephesii", greekName: "Πρὸς Ἐφεσίους", group: .newTestament),
        BookMetadata(vplCode: "PHP", chineseShortName: "腓", chineseName: "腓立比书", englishName: "Philippians", latinName: "Philippenses", greekName: "Πρὸς Φιλιππησίους", group: .newTestament),
        BookMetadata(vplCode: "COL", chineseShortName: "西", chineseName: "歌罗西书", englishName: "Colossians", latinName: "Colossenses", greekName: "Πρὸς Κολοσσαεῖς", group: .newTestament),
        BookMetadata(vplCode: "1TH", chineseShortName: "帖前", chineseName: "帖撒罗尼迦前书", englishName: "1 Thessalonians", latinName: "I Thessalonicenses", greekName: "Αʹ Θεσσαλονικεῖς", group: .newTestament),
        BookMetadata(vplCode: "2TH", chineseShortName: "帖后", chineseName: "帖撒罗尼迦后书", englishName: "2 Thessalonians", latinName: "II Thessalonicenses", greekName: "Βʹ Θεσσαλονικεῖς", group: .newTestament),
        BookMetadata(vplCode: "1TI", chineseShortName: "提前", chineseName: "提摩太前书", englishName: "1 Timothy", latinName: "I Timotheum", greekName: "Αʹ Τιμόθεον", group: .newTestament),
        BookMetadata(vplCode: "2TI", chineseShortName: "提后", chineseName: "提摩太后书", englishName: "2 Timothy", latinName: "II Timotheum", greekName: "Βʹ Τιμόθεον", group: .newTestament),
        BookMetadata(vplCode: "TIT", chineseShortName: "多", chineseName: "提多书", englishName: "Titus", latinName: "Titum", greekName: "Πρὸς Τίτον", group: .newTestament),
        BookMetadata(vplCode: "PHM", chineseShortName: "门", chineseName: "腓利门书", englishName: "Philemon", latinName: "Philemonem", greekName: "Πρὸς Φιλήμονα", group: .newTestament),
        BookMetadata(vplCode: "HEB", chineseShortName: "来", chineseName: "希伯来书", englishName: "Hebrews", latinName: "Hebraeos", greekName: "Πρὸς Ἑβραίους", group: .newTestament),
        BookMetadata(vplCode: "JAS", chineseShortName: "雅", chineseName: "雅各书", englishName: "James", latinName: "Iacobi", greekName: "Ἰακώβου", group: .newTestament),
        BookMetadata(vplCode: "1PE", chineseShortName: "彼前", chineseName: "彼得前书", englishName: "1 Peter", latinName: "I Petri", greekName: "Αʹ Πέτρου", group: .newTestament),
        BookMetadata(vplCode: "2PE", chineseShortName: "彼后", chineseName: "彼得后书", englishName: "2 Peter", latinName: "II Petri", greekName: "Βʹ Πέτρου", group: .newTestament),
        BookMetadata(vplCode: "1JN", chineseShortName: "约一", chineseName: "约翰一书", englishName: "1 John", latinName: "I Ioannis", greekName: "Αʹ Ἰωάννου", group: .newTestament),
        BookMetadata(vplCode: "2JN", chineseShortName: "约二", chineseName: "约翰二书", englishName: "2 John", latinName: "II Ioannis", greekName: "Βʹ Ἰωάννου", group: .newTestament),
        BookMetadata(vplCode: "3JN", chineseShortName: "约三", chineseName: "约翰三书", englishName: "3 John", latinName: "III Ioannis", greekName: "Γʹ Ἰωάννου", group: .newTestament),
        BookMetadata(vplCode: "JUD", chineseShortName: "犹", chineseName: "犹大书", englishName: "Jude", latinName: "Iudae", greekName: "Ἰούδα", group: .newTestament),
        BookMetadata(vplCode: "REV", chineseShortName: "启", chineseName: "启示录", englishName: "Revelation", latinName: "Apocalypsis", greekName: "Ἀποκάλυψις", group: .newTestament),
    ]
}

public enum CanonGroup: Sendable, CaseIterable { case oldTestament, deuterocanon, newTestament }

public struct BookMetadata: Sendable {
    public let vplCode: String
    public let chineseShortName: String
    public let chineseName: String
    public let englishName: String
    public let latinName: String
    public let greekName: String
    public let group: CanonGroup
}
