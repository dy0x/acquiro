import 'package:acquiro/data/preferences.dart';
import 'package:acquiro/main.dart' show loadAiProvider;
import 'package:acquiro/models/ai_configuration.dart';
import 'package:acquiro/screens/ai_api_screen.dart';
import 'package:acquiro/services/ai_service.dart';
import 'package:acquiro/theme/app_theme.dart';
import 'package:acquiro/widgets/native_menu_button.dart';
import 'package:acquiro/widgets/platform_skin.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  test('Apple is the default unless a provider was explicitly saved', () async {
    SharedPreferences.setMockInitialValues({});
    expect(
      loadAiProvider(await SharedPreferences.getInstance()),
      AiProvider.apple,
    );
    SharedPreferences.setMockInitialValues({'openAiApiKey': 'test'});
    expect(
      loadAiProvider(await SharedPreferences.getInstance()),
      AiProvider.apple,
    );
    SharedPreferences.setMockInitialValues({
      'openAiApiKey': 'test',
      'aiProvider': 'deepSeek',
    });
    expect(
      loadAiProvider(await SharedPreferences.getInstance()),
      AiProvider.deepSeek,
    );
  });

  testWidgets('provider selection, separate keys and model choice work', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appleAiAvailabilityProvider.overrideWith((ref) async => 'Available'),
        ],
        child: MaterialApp(
          theme: buildTheme(AppThemeMode.light),
          home: const AiApiScreen(),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AiApiScreen)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Available'), findsOneWidget);
    expect(container.read(premiumEnabledProvider), isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(container.read(premiumEnabledProvider), isTrue);
    expect(find.text('AI Powered features'), findsOneWidget);
    await tester.tap(find.byType(NativeMenuButton<AiProvider>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek').last);
    await tester.pumpAndSettle();
    expect(container.read(aiProviderProvider), AiProvider.deepSeek);
    await tester.tap(find.text('DeepSeek API Key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'deepseek-test-key');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(container.read(deepSeekApiKeyProvider), 'deepseek-test-key');
    expect(container.read(openAiApiKeyProvider), isEmpty);
    await tester.tap(find.byType(NativeMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('deepseek-v4-pro').last);
    await tester.pumpAndSettle();
    expect(container.read(deepSeekModelProvider), 'deepseek-v4-pro');
    for (final row in find.byType(SkinTile).evaluate()) {
      expect(
        tester.getSize(find.byWidget(row.widget)).height,
        greaterThanOrEqualTo(44),
      );
    }
    await tester.ensureVisible(find.text('Enter another model ID'));
    await tester.tap(find.text('Enter another model ID'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'custom-model');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(container.read(deepSeekModelProvider), 'custom-model');
    expect(tester.takeException(), isNull);
  });
}
