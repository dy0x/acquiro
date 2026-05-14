import 'verse.dart';
import 'language.dart';

enum CanonGroup { oldTestament, newTestament }

class Book {
  final String abbreviation;
  final String chineseName;
  final String englishName;
  final String latinName;
  final String greekName;
  final CanonGroup group;
  final List<List<Verse>> chapters;

  const Book({
    required this.abbreviation,
    required this.chineseName,
    required this.englishName,
    required this.latinName,
    required this.greekName,
    required this.group,
    required this.chapters,
  });

  int get chapterCount => chapters.length;

  bool get isOldTestament => group == CanonGroup.oldTestament;

  List<Verse> chapter(int number) {
    if (number < 1 || number > chapters.length) return const [];
    return chapters[number - 1];
  }

  String primaryNameFor(TargetLanguage language) {
    return switch (language) {
      TargetLanguage.chineseCUV => chineseName,
      TargetLanguage.latin => latinName,
      TargetLanguage.ancientGreek => greekName,
      _ => englishName,
    };
  }

  String secondaryNameFor(TargetLanguage language) {
    return switch (language) {
      TargetLanguage.chineseCUV => englishName,
      TargetLanguage.latin || TargetLanguage.ancientGreek => englishName,
      _ => '',
    };
  }
}

class BookMeta {
  final String abbr;
  final String vplCode;
  final String zh;
  final String en;
  final String la;
  final String grc;
  final CanonGroup group;

  const BookMeta({
    required this.abbr,
    required this.vplCode,
    required this.zh,
    required this.en,
    required this.la,
    required this.grc,
    required this.group,
  });

  bool get isOT => group == CanonGroup.oldTestament;

  String titleFor(TargetLanguage language) {
    return switch (language) {
      TargetLanguage.chineseCUV => zh,
      TargetLanguage.latin => la,
      TargetLanguage.ancientGreek => grc,
      _ => en,
    };
  }

  String secondaryTitleFor(TargetLanguage language) {
    return switch (language) {
      TargetLanguage.chineseCUV ||
      TargetLanguage.latin ||
      TargetLanguage.ancientGreek => en,
      _ => '',
    };
  }
}

const List<BookMeta> kBookMetadata = [
  BookMeta(
    abbr: 'Gen',
    vplCode: 'GEN',
    zh: '创世记',
    en: 'Genesis',
    la: 'Genesis',
    grc: 'Γένεσις',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Exod',
    vplCode: 'EXO',
    zh: '出埃及记',
    en: 'Exodus',
    la: 'Exodus',
    grc: 'Ἔξοδος',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Lev',
    vplCode: 'LEV',
    zh: '利未记',
    en: 'Leviticus',
    la: 'Leviticus',
    grc: 'Λευιτικόν',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Num',
    vplCode: 'NUM',
    zh: '民数记',
    en: 'Numbers',
    la: 'Numeri',
    grc: 'Ἀριθμοί',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Deut',
    vplCode: 'DEU',
    zh: '申命记',
    en: 'Deuteronomy',
    la: 'Deuteronomium',
    grc: 'Δευτερονόμιον',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Josh',
    vplCode: 'JOS',
    zh: '约书亚记',
    en: 'Joshua',
    la: 'Iosue',
    grc: 'Ἰησοῦς',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Judg',
    vplCode: 'JDG',
    zh: '士师记',
    en: 'Judges',
    la: 'Iudicum',
    grc: 'Κριταί',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Ruth',
    vplCode: 'RUT',
    zh: '路得记',
    en: 'Ruth',
    la: 'Ruth',
    grc: 'Ῥούθ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: '1Sam',
    vplCode: '1SA',
    zh: '撒母耳记上',
    en: '1 Samuel',
    la: 'I Samuelis',
    grc: 'Αʹ Βασιλειῶν',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: '2Sam',
    vplCode: '2SA',
    zh: '撒母耳记下',
    en: '2 Samuel',
    la: 'II Samuelis',
    grc: 'Βʹ Βασιλειῶν',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: '1Kgs',
    vplCode: '1KI',
    zh: '列王纪上',
    en: '1 Kings',
    la: 'I Regum',
    grc: 'Γʹ Βασιλειῶν',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: '2Kgs',
    vplCode: '2KI',
    zh: '列王纪下',
    en: '2 Kings',
    la: 'II Regum',
    grc: 'Δʹ Βασιλειῶν',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: '1Chr',
    vplCode: '1CH',
    zh: '历代志上',
    en: '1 Chronicles',
    la: 'I Paralipomenon',
    grc: 'Αʹ Παραλειπομένων',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: '2Chr',
    vplCode: '2CH',
    zh: '历代志下',
    en: '2 Chronicles',
    la: 'II Paralipomenon',
    grc: 'Βʹ Παραλειπομένων',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Ezra',
    vplCode: 'EZR',
    zh: '以斯拉记',
    en: 'Ezra',
    la: 'Esdrae',
    grc: 'Ἔσδρας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Neh',
    vplCode: 'NEH',
    zh: '尼希米记',
    en: 'Nehemiah',
    la: 'Nehemiae',
    grc: 'Νεεμίας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Esth',
    vplCode: 'EST',
    zh: '以斯帖记',
    en: 'Esther',
    la: 'Esther',
    grc: 'Ἐσθήρ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Job',
    vplCode: 'JOB',
    zh: '约伯记',
    en: 'Job',
    la: 'Iob',
    grc: 'Ἰώβ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Ps',
    vplCode: 'PSA',
    zh: '诗篇',
    en: 'Psalms',
    la: 'Psalmi',
    grc: 'Ψαλμοί',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Prov',
    vplCode: 'PRO',
    zh: '箴言',
    en: 'Proverbs',
    la: 'Proverbia',
    grc: 'Παροιμίαι',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Eccl',
    vplCode: 'ECC',
    zh: '传道书',
    en: 'Ecclesiastes',
    la: 'Ecclesiastes',
    grc: 'Ἐκκλησιαστής',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Song',
    vplCode: 'SNG',
    zh: '雅歌',
    en: 'Song of Solomon',
    la: 'Canticum Canticorum',
    grc: 'ᾎσμα ᾈσμάτων',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Isa',
    vplCode: 'ISA',
    zh: '以赛亚书',
    en: 'Isaiah',
    la: 'Isaias',
    grc: 'Ἠσαΐας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Jer',
    vplCode: 'JER',
    zh: '耶利米书',
    en: 'Jeremiah',
    la: 'Ieremias',
    grc: 'Ἱερεμίας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Lam',
    vplCode: 'LAM',
    zh: '耶利米哀歌',
    en: 'Lamentations',
    la: 'Lamentationes',
    grc: 'Θρῆνοι',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Ezek',
    vplCode: 'EZK',
    zh: '以西结书',
    en: 'Ezekiel',
    la: 'Ezechiel',
    grc: 'Ἰεζεκιήλ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Dan',
    vplCode: 'DAN',
    zh: '但以理书',
    en: 'Daniel',
    la: 'Daniel',
    grc: 'Δανιήλ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Hos',
    vplCode: 'HOS',
    zh: '何西阿书',
    en: 'Hosea',
    la: 'Osee',
    grc: 'Ὡσηέ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Joel',
    vplCode: 'JOL',
    zh: '约珥书',
    en: 'Joel',
    la: 'Ioel',
    grc: 'Ἰωήλ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Amos',
    vplCode: 'AMO',
    zh: '阿摩司书',
    en: 'Amos',
    la: 'Amos',
    grc: 'Ἀμώς',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Obad',
    vplCode: 'OBA',
    zh: '俄巴底亚书',
    en: 'Obadiah',
    la: 'Abdias',
    grc: 'Ἀβδιού',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Jonah',
    vplCode: 'JON',
    zh: '约拿书',
    en: 'Jonah',
    la: 'Ionas',
    grc: 'Ἰωνᾶς',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Mic',
    vplCode: 'MIC',
    zh: '弥迦书',
    en: 'Micah',
    la: 'Michaeas',
    grc: 'Μιχαίας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Nah',
    vplCode: 'NAM',
    zh: '那鸿书',
    en: 'Nahum',
    la: 'Nahum',
    grc: 'Ναούμ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Hab',
    vplCode: 'HAB',
    zh: '哈巴谷书',
    en: 'Habakkuk',
    la: 'Habacuc',
    grc: 'Ἀμβακούμ',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Zeph',
    vplCode: 'ZEP',
    zh: '西番雅书',
    en: 'Zephaniah',
    la: 'Sophonias',
    grc: 'Σοφονίας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Hag',
    vplCode: 'HAG',
    zh: '哈该书',
    en: 'Haggai',
    la: 'Aggaeus',
    grc: 'Ἀγγαῖος',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Zech',
    vplCode: 'ZEC',
    zh: '撒迦利亚书',
    en: 'Zechariah',
    la: 'Zacharias',
    grc: 'Ζαχαρίας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Mal',
    vplCode: 'MAL',
    zh: '玛拉基书',
    en: 'Malachi',
    la: 'Malachias',
    grc: 'Μαλαχίας',
    group: CanonGroup.oldTestament,
  ),
  BookMeta(
    abbr: 'Matt',
    vplCode: 'MAT',
    zh: '马太福音',
    en: 'Matthew',
    la: 'Matthaeus',
    grc: 'Κατὰ Ματθαῖον',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Mark',
    vplCode: 'MRK',
    zh: '马可福音',
    en: 'Mark',
    la: 'Marcus',
    grc: 'Κατὰ Μᾶρκον',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Luke',
    vplCode: 'LUK',
    zh: '路加福音',
    en: 'Luke',
    la: 'Lucas',
    grc: 'Κατὰ Λουκᾶν',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'John',
    vplCode: 'JHN',
    zh: '约翰福音',
    en: 'John',
    la: 'Ioannes',
    grc: 'Κατὰ Ἰωάννην',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Acts',
    vplCode: 'ACT',
    zh: '使徒行传',
    en: 'Acts',
    la: 'Actus',
    grc: 'Πράξεις',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Rom',
    vplCode: 'ROM',
    zh: '罗马书',
    en: 'Romans',
    la: 'Romani',
    grc: 'Πρὸς Ῥωμαίους',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '1Cor',
    vplCode: '1CO',
    zh: '哥林多前书',
    en: '1 Corinthians',
    la: 'I Corinthii',
    grc: 'Αʹ Κορινθίους',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '2Cor',
    vplCode: '2CO',
    zh: '哥林多后书',
    en: '2 Corinthians',
    la: 'II Corinthii',
    grc: 'Βʹ Κορινθίους',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Gal',
    vplCode: 'GAL',
    zh: '加拉太书',
    en: 'Galatians',
    la: 'Galatae',
    grc: 'Πρὸς Γαλάτας',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Eph',
    vplCode: 'EPH',
    zh: '以弗所书',
    en: 'Ephesians',
    la: 'Ephesii',
    grc: 'Πρὸς Ἐφεσίους',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Phil',
    vplCode: 'PHP',
    zh: '腓立比书',
    en: 'Philippians',
    la: 'Philippenses',
    grc: 'Πρὸς Φιλιππησίους',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Col',
    vplCode: 'COL',
    zh: '歌罗西书',
    en: 'Colossians',
    la: 'Colossenses',
    grc: 'Πρὸς Κολοσσαεῖς',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '1Thess',
    vplCode: '1TH',
    zh: '帖撒罗尼迦前书',
    en: '1 Thessalonians',
    la: 'I Thessalonicenses',
    grc: 'Αʹ Θεσσαλονικεῖς',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '2Thess',
    vplCode: '2TH',
    zh: '帖撒罗尼迦后书',
    en: '2 Thessalonians',
    la: 'II Thessalonicenses',
    grc: 'Βʹ Θεσσαλονικεῖς',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '1Tim',
    vplCode: '1TI',
    zh: '提摩太前书',
    en: '1 Timothy',
    la: 'I Timotheum',
    grc: 'Αʹ Τιμόθεον',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '2Tim',
    vplCode: '2TI',
    zh: '提摩太后书',
    en: '2 Timothy',
    la: 'II Timotheum',
    grc: 'Βʹ Τιμόθεον',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Titus',
    vplCode: 'TIT',
    zh: '提多书',
    en: 'Titus',
    la: 'Titum',
    grc: 'Πρὸς Τίτον',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Phlm',
    vplCode: 'PHM',
    zh: '腓利门书',
    en: 'Philemon',
    la: 'Philemonem',
    grc: 'Πρὸς Φιλήμονα',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Heb',
    vplCode: 'HEB',
    zh: '希伯来书',
    en: 'Hebrews',
    la: 'Hebraeos',
    grc: 'Πρὸς Ἑβραίους',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Jas',
    vplCode: 'JAS',
    zh: '雅各书',
    en: 'James',
    la: 'Iacobi',
    grc: 'Ἰακώβου',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '1Pet',
    vplCode: '1PE',
    zh: '彼得前书',
    en: '1 Peter',
    la: 'I Petri',
    grc: 'Αʹ Πέτρου',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '2Pet',
    vplCode: '2PE',
    zh: '彼得后书',
    en: '2 Peter',
    la: 'II Petri',
    grc: 'Βʹ Πέτρου',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '1John',
    vplCode: '1JN',
    zh: '约翰一书',
    en: '1 John',
    la: 'I Ioannis',
    grc: 'Αʹ Ἰωάννου',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '2John',
    vplCode: '2JN',
    zh: '约翰二书',
    en: '2 John',
    la: 'II Ioannis',
    grc: 'Βʹ Ἰωάννου',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: '3John',
    vplCode: '3JN',
    zh: '约翰三书',
    en: '3 John',
    la: 'III Ioannis',
    grc: 'Γʹ Ἰωάννου',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Jude',
    vplCode: 'JUD',
    zh: '犹大书',
    en: 'Jude',
    la: 'Iudae',
    grc: 'Ἰούδα',
    group: CanonGroup.newTestament,
  ),
  BookMeta(
    abbr: 'Rev',
    vplCode: 'REV',
    zh: '启示录',
    en: 'Revelation',
    la: 'Apocalypsis',
    grc: 'Ἀποκάλυψις',
    group: CanonGroup.newTestament,
  ),
];

final Map<String, BookMeta> kBookMetadataByAbbr = {
  for (final meta in kBookMetadata) meta.abbr: meta,
};

final Map<String, BookMeta> kBookMetadataByVplCode = {
  for (final meta in kBookMetadata) meta.vplCode: meta,
};

BookMeta bookMetaForAbbr(String abbr) {
  return kBookMetadataByAbbr[abbr] ??
      BookMeta(
        abbr: abbr,
        vplCode: abbr,
        zh: abbr,
        en: abbr,
        la: abbr,
        grc: abbr,
        group: CanonGroup.oldTestament,
      );
}
