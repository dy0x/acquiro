import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'search_text.dart';

final searchHistoryProvider =
    NotifierProvider<SearchHistoryNotifier, List<String>>(
      SearchHistoryNotifier.new,
    );

class SearchHistoryNotifier extends Notifier<List<String>> {
  SearchHistoryNotifier([this.initial = const []]);

  static const maxEntries = 20;

  final List<String> initial;

  @override
  List<String> build() => List.unmodifiable(_normalize(initial));

  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    state = List.unmodifiable(_normalize([trimmed, ...state]));
  }

  void remove(String query) {
    final key = foldSearchText(query.trim());
    state = List.unmodifiable(
      state.where((item) => foldSearchText(item) != key),
    );
  }

  void clear() => state = const [];

  static List<String> _normalize(Iterable<String> items) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in items) {
      final trimmed = item.trim();
      if (trimmed.isEmpty || !seen.add(foldSearchText(trimmed))) continue;
      result.add(trimmed);
      if (result.length == maxEntries) break;
    }
    return result;
  }
}
