import 'verse.dart';

class Book {
  final String abbreviation;
  final String chineseName;
  final String englishName;
  final List<List<Verse>> chapters;

  const Book({
    required this.abbreviation,
    required this.chineseName,
    required this.englishName,
    required this.chapters,
  });

  int get chapterCount => chapters.length;

  List<Verse> chapter(int number) {
    if (number < 1 || number > chapters.length) return const [];
    return chapters[number - 1];
  }
}

typedef BookMeta = ({String abbr, String zh, String en, bool isOT});

const List<BookMeta> kBookMetadata = [
  (abbr: 'Gen',    zh: '创世记',        en: 'Genesis',           isOT: true),
  (abbr: 'Exod',   zh: '出埃及记',      en: 'Exodus',            isOT: true),
  (abbr: 'Lev',    zh: '利未记',        en: 'Leviticus',         isOT: true),
  (abbr: 'Num',    zh: '民数记',        en: 'Numbers',           isOT: true),
  (abbr: 'Deut',   zh: '申命记',        en: 'Deuteronomy',       isOT: true),
  (abbr: 'Josh',   zh: '约书亚记',      en: 'Joshua',            isOT: true),
  (abbr: 'Judg',   zh: '士师记',        en: 'Judges',            isOT: true),
  (abbr: 'Ruth',   zh: '路得记',        en: 'Ruth',              isOT: true),
  (abbr: '1Sam',   zh: '撒母耳记上',    en: '1 Samuel',          isOT: true),
  (abbr: '2Sam',   zh: '撒母耳记下',    en: '2 Samuel',          isOT: true),
  (abbr: '1Kgs',   zh: '列王纪上',      en: '1 Kings',           isOT: true),
  (abbr: '2Kgs',   zh: '列王纪下',      en: '2 Kings',           isOT: true),
  (abbr: '1Chr',   zh: '历代志上',      en: '1 Chronicles',      isOT: true),
  (abbr: '2Chr',   zh: '历代志下',      en: '2 Chronicles',      isOT: true),
  (abbr: 'Ezra',   zh: '以斯拉记',      en: 'Ezra',              isOT: true),
  (abbr: 'Neh',    zh: '尼希米记',      en: 'Nehemiah',          isOT: true),
  (abbr: 'Esth',   zh: '以斯帖记',      en: 'Esther',            isOT: true),
  (abbr: 'Job',    zh: '约伯记',        en: 'Job',               isOT: true),
  (abbr: 'Ps',     zh: '诗篇',          en: 'Psalms',            isOT: true),
  (abbr: 'Prov',   zh: '箴言',          en: 'Proverbs',          isOT: true),
  (abbr: 'Eccl',   zh: '传道书',        en: 'Ecclesiastes',      isOT: true),
  (abbr: 'Song',   zh: '雅歌',          en: 'Song of Solomon',   isOT: true),
  (abbr: 'Isa',    zh: '以赛亚书',      en: 'Isaiah',            isOT: true),
  (abbr: 'Jer',    zh: '耶利米书',      en: 'Jeremiah',          isOT: true),
  (abbr: 'Lam',    zh: '耶利米哀歌',    en: 'Lamentations',      isOT: true),
  (abbr: 'Ezek',   zh: '以西结书',      en: 'Ezekiel',           isOT: true),
  (abbr: 'Dan',    zh: '但以理书',      en: 'Daniel',            isOT: true),
  (abbr: 'Hos',    zh: '何西阿书',      en: 'Hosea',             isOT: true),
  (abbr: 'Joel',   zh: '约珥书',        en: 'Joel',              isOT: true),
  (abbr: 'Amos',   zh: '阿摩司书',      en: 'Amos',              isOT: true),
  (abbr: 'Obad',   zh: '俄巴底亚书',    en: 'Obadiah',           isOT: true),
  (abbr: 'Jonah',  zh: '约拿书',        en: 'Jonah',             isOT: true),
  (abbr: 'Mic',    zh: '弥迦书',        en: 'Micah',             isOT: true),
  (abbr: 'Nah',    zh: '那鸿书',        en: 'Nahum',             isOT: true),
  (abbr: 'Hab',    zh: '哈巴谷书',      en: 'Habakkuk',          isOT: true),
  (abbr: 'Zeph',   zh: '西番雅书',      en: 'Zephaniah',         isOT: true),
  (abbr: 'Hag',    zh: '哈该书',        en: 'Haggai',            isOT: true),
  (abbr: 'Zech',   zh: '撒迦利亚书',    en: 'Zechariah',         isOT: true),
  (abbr: 'Mal',    zh: '玛拉基书',      en: 'Malachi',           isOT: true),
  (abbr: 'Matt',   zh: '马太福音',      en: 'Matthew',           isOT: false),
  (abbr: 'Mark',   zh: '马可福音',      en: 'Mark',              isOT: false),
  (abbr: 'Luke',   zh: '路加福音',      en: 'Luke',              isOT: false),
  (abbr: 'John',   zh: '约翰福音',      en: 'John',              isOT: false),
  (abbr: 'Acts',   zh: '使徒行传',      en: 'Acts',              isOT: false),
  (abbr: 'Rom',    zh: '罗马书',        en: 'Romans',            isOT: false),
  (abbr: '1Cor',   zh: '哥林多前书',    en: '1 Corinthians',     isOT: false),
  (abbr: '2Cor',   zh: '哥林多后书',    en: '2 Corinthians',     isOT: false),
  (abbr: 'Gal',    zh: '加拉太书',      en: 'Galatians',         isOT: false),
  (abbr: 'Eph',    zh: '以弗所书',      en: 'Ephesians',         isOT: false),
  (abbr: 'Phil',   zh: '腓立比书',      en: 'Philippians',       isOT: false),
  (abbr: 'Col',    zh: '歌罗西书',      en: 'Colossians',        isOT: false),
  (abbr: '1Thess', zh: '帖撒罗尼迦前书', en: '1 Thessalonians',  isOT: false),
  (abbr: '2Thess', zh: '帖撒罗尼迦后书', en: '2 Thessalonians',  isOT: false),
  (abbr: '1Tim',   zh: '提摩太前书',    en: '1 Timothy',         isOT: false),
  (abbr: '2Tim',   zh: '提摩太后书',    en: '2 Timothy',         isOT: false),
  (abbr: 'Titus',  zh: '提多书',        en: 'Titus',             isOT: false),
  (abbr: 'Phlm',   zh: '腓利门书',      en: 'Philemon',          isOT: false),
  (abbr: 'Heb',    zh: '希伯来书',      en: 'Hebrews',           isOT: false),
  (abbr: 'Jas',    zh: '雅各书',        en: 'James',             isOT: false),
  (abbr: '1Pet',   zh: '彼得前书',      en: '1 Peter',           isOT: false),
  (abbr: '2Pet',   zh: '彼得后书',      en: '2 Peter',           isOT: false),
  (abbr: '1John',  zh: '约翰一书',      en: '1 John',            isOT: false),
  (abbr: '2John',  zh: '约翰二书',      en: '2 John',            isOT: false),
  (abbr: '3John',  zh: '约翰三书',      en: '3 John',            isOT: false),
  (abbr: 'Jude',   zh: '犹大书',        en: 'Jude',              isOT: false),
  (abbr: 'Rev',    zh: '启示录',        en: 'Revelation',        isOT: false),
];
