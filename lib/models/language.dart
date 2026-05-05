enum TargetLanguage {
  chineseCUV(
    displayName: 'Chinese',
    nativeName: '中文',
    subtitle: '和合本 · CUV 1919',
    available: true,
  ),
  ancientGreek(
    displayName: 'Ancient Greek',
    nativeName: 'Ελληνικά',
    subtitle: 'Coming soon',
    available: false,
  ),
  hebrew(
    displayName: 'Hebrew',
    nativeName: 'עברית',
    subtitle: 'Coming soon',
    available: false,
  ),
  latin(
    displayName: 'Latin',
    nativeName: 'Latina',
    subtitle: 'Vulgate · Coming soon',
    available: false,
  );

  final String displayName;
  final String nativeName;
  final String subtitle;
  final bool available;

  const TargetLanguage({
    required this.displayName,
    required this.nativeName,
    required this.subtitle,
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
