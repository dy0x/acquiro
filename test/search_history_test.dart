import 'package:acquiro/data/search_history_provider.dart';
import 'package:acquiro/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SearchHistoryNotifier notifierOf(ProviderContainer container) =>
      container.read(searchHistoryProvider.notifier);

  test('add trims, ignores empty and moves duplicates to the front', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final history = notifierOf(container);
    history.add('  love ');
    history.add('   ');
    history.add('神');
    history.add('LOVE');
    history.add('Jacob’s');
    history.add("jacob's");
    expect(container.read(searchHistoryProvider), ["jacob's", 'LOVE', '神']);
  });

  test('history keeps the 20 most recent searches', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final history = notifierOf(container);
    for (var i = 0; i < 25; i++) {
      history.add('q$i');
    }
    final state = container.read(searchHistoryProvider);
    expect(state, hasLength(SearchHistoryNotifier.maxEntries));
    expect(state.first, 'q24');
    expect(state.last, 'q5');
  });

  test('remove and clear', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final history = notifierOf(container);
    history.add('a');
    history.add('b');
    history.add('c');
    history.remove('B');
    expect(container.read(searchHistoryProvider), ['c', 'a']);
    history.clear();
    expect(container.read(searchHistoryProvider), isEmpty);
  });

  test('history persists across containers', () async {
    SharedPreferences.setMockInitialValues({
      'searchHistory': ['old', 'OLD', '', 'other'],
    });
    final prefs = await SharedPreferences.getInstance();
    ProviderContainer launch() => ProviderContainer(
      overrides: [
        searchHistoryProvider.overrideWith(
          () => SearchHistoryNotifier(loadSearchHistory(prefs)),
        ),
      ],
      observers: [PrefsObserver(prefs)],
    );
    var container = launch();
    expect(container.read(searchHistoryProvider), ['old', 'other']);
    notifierOf(container).add('new');
    container.dispose();
    container = launch();
    expect(container.read(searchHistoryProvider), ['new', 'old', 'other']);
    notifierOf(container).clear();
    container.dispose();
    expect(prefs.getStringList('searchHistory'), isEmpty);
  });
}
