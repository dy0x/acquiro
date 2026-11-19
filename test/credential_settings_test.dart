import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/models/ai_configuration.dart';
import 'package:acquiro/screens/ai_api_screen.dart';
import 'package:acquiro/services/credential_store.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FailedStore extends CredentialStore {
  @override
  Future<void> save(String key, String value) async {
    throw Exception('private-secret');
  }
}

void main() {
  testWidgets('failed key save preserves active key and shows safe error', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        aiProviderProvider.overrideWith((ref) => AiProvider.openAi),
        openAiApiKeyProvider.overrideWith((ref) => 'original-key'),
        credentialStoreProvider.overrideWithValue(FailedStore()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const AiApiScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Word Audio'), findsNothing);
    await tester.tap(find.text('OpenAI API Key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'private-secret');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(container.read(openAiApiKeyProvider), 'original-key');
    expect(
      find.textContaining('Could not save the API key securely'),
      findsOneWidget,
    );
    expect(find.text('private-secret'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
