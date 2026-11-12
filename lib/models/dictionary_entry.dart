class DictionaryFrequency {
  final String source;
  final int? rank;
  final int? listSize;
  final String displayValue;

  const DictionaryFrequency({
    required this.source,
    required this.rank,
    required this.displayValue,
    this.listSize,
  });
}

class DictionaryEntry {
  final List<DictionaryEntry> alternatives;
  final String term;
  final String reading;
  final List<String> glosses;
  final List<DictionaryFrequency> frequencies;

  const DictionaryEntry({
    this.alternatives = const [],
    required this.term,
    required this.reading,
    required this.glosses,
    this.frequencies = const [],
  });

  List<String> get dictionaryGlosses => [
    ...glosses,
    for (final alternative in alternatives)
      '${alternative.reading}: ${alternative.glosses.join('; ')}',
  ];

  DictionaryFrequency? get frequency {
    if (frequencies.isEmpty) return null;
    return frequencies.reduce((best, next) {
      final bestRank = best.rank;
      final nextRank = next.rank;
      if (bestRank == null) return nextRank == null ? best : next;
      if (nextRank == null) return best;
      return nextRank < bestRank ? next : best;
    });
  }

  DictionaryEntry copyWith({
    List<DictionaryEntry>? alternatives,
    String? term,
    String? reading,
    List<String>? glosses,
    List<DictionaryFrequency>? frequencies,
    bool clearFrequencies = false,
  }) {
    return DictionaryEntry(
      alternatives: alternatives ?? this.alternatives,
      term: term ?? this.term,
      reading: reading ?? this.reading,
      glosses: glosses ?? this.glosses,
      frequencies: clearFrequencies
          ? const []
          : frequencies ?? this.frequencies,
    );
  }
}
