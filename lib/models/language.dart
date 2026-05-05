enum TargetLanguage {
  chineseCUV(
    displayName: 'Chinese',
    nativeName: '中文',
    subtitle: '和合本 · CUV 1919',
    shortName: '和合本',
    fontSizeScale: 1.1,
    available: true,
  ),
  ancientGreek(
    displayName: 'Ancient Greek',
    nativeName: 'Ελληνικά',
    subtitle: 'Coming soon',
    shortName: 'GRK',
    fontSizeScale: 1.0,
    available: false,
  ),
  hebrew(
    displayName: 'Hebrew',
    nativeName: 'עברית',
    subtitle: 'Coming soon',
    shortName: 'HEB',
    fontSizeScale: 1.0,
    available: false,
  ),
  latin(
    displayName: 'Latin',
    nativeName: 'Latina',
    subtitle: 'Biblia Sacra Vulgata',
    shortName: 'VUL',
    fontSizeScale: 1.0,
    available: true,
  );

  final String displayName;
  final String nativeName;
  final String subtitle;
  final String shortName;
  final double fontSizeScale;
  final bool available;

  const TargetLanguage({
    required this.displayName,
    required this.nativeName,
    required this.subtitle,
    required this.shortName,
    required this.fontSizeScale,
    required this.available,
  });
}

enum NativeLanguage {
  english(
    displayName: 'English',
    subtitle: 'KJV 1611',
    shortName: 'KJV',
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

enum ReadingMode { verse, paragraph }
