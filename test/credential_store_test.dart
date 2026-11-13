import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:acquiro/services/credential_store.dart';

class FailingStorage extends FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    dynamic iOptions,
    dynamic aOptions,
    dynamic lOptions,
    dynamic webOptions,
    dynamic mOptions,
    dynamic wOptions,
  }) async => throw Exception('secret-value');
  @override
  Future<void> write({
    required String key,
    required String? value,
    dynamic iOptions,
    dynamic aOptions,
    dynamic lOptions,
    dynamic webOptions,
    dynamic mOptions,
    dynamic wOptions,
  }) async => throw Exception(value);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clears legacy keys without changing unrelated preferences', () async {
    SharedPreferences.setMockInitialValues({
      'openAiApiKey': 'old-openai',
      'deepSeekApiKey': 'old-deepseek',
      'savedVerses': 'keep',
      'openAiModel': 'keep-model',
    });
    final prefs = await SharedPreferences.getInstance();
    expect(await clearPlaintextCredentials(prefs), isTrue);
    expect(prefs.containsKey('openAiApiKey'), isFalse);
    expect(prefs.containsKey('deepSeekApiKey'), isFalse);
    expect(prefs.getString('savedVerses'), 'keep');
    expect(prefs.getString('openAiModel'), 'keep-model');
    expect(await clearPlaintextCredentials(prefs), isFalse);
  });

  test('secure keys persist, remain independent, and can be removed', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = CredentialStore();
    await store.save('openAiApiKey', 'new-openai');
    await store.save('deepSeekApiKey', 'new-deepseek');
    expect(await CredentialStore().read('openAiApiKey'), 'new-openai');
    await store.save('openAiApiKey', '');
    expect(await store.read('openAiApiKey'), '');
    expect(await store.read('deepSeekApiKey'), 'new-deepseek');
  });

  test('storage exceptions never include underlying secret values', () async {
    final store = CredentialStore(storage: FailingStorage());
    for (final operation in [
      store.read('openAiApiKey'),
      store.save('openAiApiKey', 'secret-value'),
    ]) {
      await expectLater(
        operation,
        throwsA(
          isA<CredentialStorageException>().having(
            (error) => error.toString(),
            'message',
            isNot(contains('secret-value')),
          ),
        ),
      );
    }
  });
}
