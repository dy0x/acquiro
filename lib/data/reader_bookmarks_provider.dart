import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/reader_bookmark.dart';

class ReaderBookmarksNotifier extends StateNotifier<List<ReaderBookmark>> {
  ReaderBookmarksNotifier([List<ReaderBookmark> initial = const []])
    : super(initial.take(maxBookmarks).toList());

  static const maxBookmarks = 4;

  bool contains(ReaderBookmark bookmark) => state.contains(bookmark);

  bool add(ReaderBookmark bookmark) {
    if (contains(bookmark)) return true;
    if (state.length >= maxBookmarks) return false;
    state = [...state, bookmark];
    return true;
  }

  /// Puts a removed tab back where it was, for Undo.
  void restore(ReaderBookmark bookmark, int index) {
    if (contains(bookmark) || state.length >= maxBookmarks) return;
    final next = [...state]..insert(index.clamp(0, state.length), bookmark);
    state = next;
  }

  void remove(ReaderBookmark bookmark) {
    state = state.where((item) => item != bookmark).toList();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.length) return;
    if (newIndex < 0 || newIndex > state.length) return;
    final next = [...state];
    final item = next.removeAt(oldIndex);
    if (newIndex > oldIndex) newIndex -= 1;
    next.insert(newIndex, item);
    state = next;
  }
}

final readerBookmarksProvider =
    StateNotifierProvider<ReaderBookmarksNotifier, List<ReaderBookmark>>(
      (ref) => ReaderBookmarksNotifier(),
    );
