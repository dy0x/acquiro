import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/saved_verse.dart';

final savedVersesProvider =
    NotifierProvider<SavedVersesNotifier, List<SavedVerse>>(
      SavedVersesNotifier.new,
    );

class SavedVersesNotifier extends Notifier<List<SavedVerse>> {
  SavedVersesNotifier([this.initial = const []]);

  final List<SavedVerse> initial;

  @override
  List<SavedVerse> build() => List.unmodifiable(initial.toSet());

  int remove(SavedVerse verse) {
    final index = state.indexOf(verse);
    if (index >= 0) state = state.where((item) => item != verse).toList();
    return index;
  }

  void restore(SavedVerse verse, int index) {
    if (index < 0 || state.contains(verse)) return;
    final next = [...state];
    next.insert(index.clamp(0, next.length), verse);
    state = next;
  }

  void toggle(SavedVerse v) {
    final exists = state.contains(v);
    state = exists ? state.where((s) => s != v).toList() : [...state, v];
  }

  bool isSaved(SavedVerse v) => state.contains(v);
}
