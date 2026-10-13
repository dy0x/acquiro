enum LanguageStage { stable, alpha, beta }

enum TargetLanguage {
  chineseCUV(
    displayName: 'Chinese',
    nativeName: '中文',
    subtitle: '和合本 · CUV 1919',
    shortName: '和合本',
    fontSizeScale: 1.1,
    available: true,
    stage: LanguageStage.stable,
  ),
  ancientGreek(
    displayName: 'Ancient Greek',
    nativeName: 'Ελληνικά',
    subtitle: 'Septuagint + Byzantine NT',
    shortName: 'GRK',
    fontSizeScale: 1.0,
    available: true,
    stage: LanguageStage.alpha,
  ),
  hebrew(
    displayName: 'Hebrew',
    nativeName: 'עברית',
    subtitle: 'Coming soon',
    shortName: 'HEB',
    fontSizeScale: 1.0,
    available: false,
    stage: LanguageStage.stable,
  ),
  latin(
    displayName: 'Latin',
    nativeName: 'Latina',
    subtitle: 'Biblia Sacra Vulgata',
    shortName: 'VUL',
    fontSizeScale: 1.0,
    available: true,
    stage: LanguageStage.alpha,
  );

  final String displayName;
  final String nativeName;
  final String subtitle;
  final String shortName;
  final double fontSizeScale;
  final bool available;
  final LanguageStage stage;

  const TargetLanguage({
    required this.displayName,
    required this.nativeName,
    required this.subtitle,
    required this.shortName,
    required this.fontSizeScale,
    required this.available,
    required this.stage,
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
    isPremium: false,
    isRemote: false,
  ),
  asv(
    displayName: 'American Standard Version',
    subtitle: 'ASV 1901',
    shortName: 'ASV',
    assetName: 'eng-asv_vpl.txt',
    isPremium: false,
    isRemote: false,
  ),
  douayRheims(
    displayName: 'Douay-Rheims',
    subtitle: 'Challoner 1899',
    shortName: 'DRA',
    assetName: 'engDRA_vpl.txt',
    isPremium: false,
    isRemote: false,
  ),
  esv(
    displayName: 'English Standard Version',
    subtitle: 'ESV via API',
    shortName: 'ESV',
    assetName: null,
    isPremium: true,
    isRemote: true,
  ),
  bsb(
    displayName: 'Berean Standard Bible',
    subtitle: 'BSB · Public domain',
    shortName: 'BSB',
    assetName: 'bsb.txt',
    isPremium: false,
    isRemote: false,
  );

  final String displayName;
  final String subtitle;
  final String shortName;
  final String? assetName;
  final bool isPremium;
  final bool isRemote;

  const EnglishBibleVersion({
    required this.displayName,
    required this.subtitle,
    required this.shortName,
    required this.assetName,
    required this.isPremium,
    required this.isRemote,
  });
}

enum ReadingMode { verse, paragraph }
