import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/saved_verse.dart';

final savedVersesProvider =
    NotifierProvider<SavedVersesNotifier, List<SavedVerse>>(
  SavedVersesNotifier.new,
);

class SavedVersesNotifier extends Notifier<List<SavedVerse>> {
  @override
  List<SavedVerse> build() => [];

  void toggle(SavedVerse v) {
    final exists = state.contains(v);
    state = exists
        ? state.where((s) => s != v).toList()
        : [...state, v];
  }

  bool isSaved(SavedVerse v) => state.contains(v);
}
