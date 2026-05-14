enum TargetLanguage {
  chineseCUV(
    displayName: 'Chinese',
    nativeName: '中文',
    subtitle: '和合本 · CUV 1919',
    shortName: '和合本',
    fontSizeScale: 1.1,
    available: true,
    isBeta: false,
  ),
  ancientGreek(
    displayName: 'Ancient Greek',
    nativeName: 'Ελληνικά',
    subtitle: 'Septuagint + Byzantine NT',
    shortName: 'GRK',
    fontSizeScale: 1.0,
    available: true,
    isBeta: true,
  ),
  hebrew(
    displayName: 'Hebrew',
    nativeName: 'עברית',
    subtitle: 'Coming soon',
    shortName: 'HEB',
    fontSizeScale: 1.0,
    available: false,
    isBeta: false,
  ),
  latin(
    displayName: 'Latin',
    nativeName: 'Latina',
    subtitle: 'Biblia Sacra Vulgata',
    shortName: 'VUL',
    fontSizeScale: 1.0,
    available: true,
    isBeta: true,
  );

  final String displayName;
  final String nativeName;
  final String subtitle;
  final String shortName;
  final double fontSizeScale;
  final bool available;
  final bool isBeta;

  const TargetLanguage({
    required this.displayName,
    required this.nativeName,
    required this.subtitle,
    required this.shortName,
    required this.fontSizeScale,
    required this.available,
    required this.isBeta,
  });
}

enum NativeLanguage {
  english(
    displayName: 'English',
    subtitle: 'Select a version below',
    shortName: 'ENG',
    available: true,
  );

  final String displayName;
  final String subtitle;
  final String shortName;
  final bool available;

  const NativeLanguage({
    required this.displayName,
    required this.subtitle,
    required this.shortName,
    required this.available,
  });
}

enum EnglishBibleVersion {
  kjv(
    displayName: 'King James Version',
    subtitle: 'KJV 1611',
    shortName: 'KJV',
    assetName: 'kjv.txt',
  ),
  asv(
    displayName: 'American Standard Version',
    subtitle: 'ASV 1901',
    shortName: 'ASV',
    assetName: 'eng-asv_vpl.txt',
  ),
  douayRheims(
    displayName: 'Douay-Rheims',
    subtitle: 'Challoner 1899',
    shortName: 'DRA',
    assetName: 'engDRA_vpl.txt',
  );

  final String displayName;
  final String subtitle;
  final String shortName;
  final String assetName;

  const EnglishBibleVersion({
    required this.displayName,
    required this.subtitle,
    required this.shortName,
    required this.assetName,
  });
}

enum ReadingMode { verse, paragraph }
