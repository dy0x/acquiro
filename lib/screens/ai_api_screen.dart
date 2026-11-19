import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../models/ai_configuration.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';
import '../widgets/native_menu_button.dart';
import '../widgets/platform_skin.dart';
import '../services/credential_store.dart';

class AiApiScreen extends ConsumerWidget {
  const AiApiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final provider = ref.watch(aiProviderProvider);
    final appleAvailability = ref.watch(appleAiAvailabilityProvider);
    final openAiKey = ref.watch(openAiApiKeyProvider);
    final deepSeekKey = ref.watch(deepSeekApiKeyProvider);
    final model = provider == AiProvider.deepSeek
        ? ref.watch(deepSeekModelProvider)
        : ref.watch(openAiModelProvider);
    final presets = provider == AiProvider.deepSeek
        ? ['deepseek-flash', 'deepseek-v4-pro']
        : ['gpt-5.4-mini', 'gpt-4.1-mini'];
    final models = {...presets, model};
    return Scaffold(
      appBar: AppBar(title: const Text('AI API')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            if (ref.watch(credentialsClearedProvider))
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Text(
                  'Previously saved API keys were removed. Enter them again to use cloud AI.',
                ),
              ),
            if (ref.watch(credentialStorageErrorProvider))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Semantics(
                  liveRegion: true,
                  child: const Text(
                    'Could not open secure storage. Restart the app to try again.',
                  ),
                ),
              ),
            SkinGroup(
              label: 'AI SETTINGS',
              children: [
                SkinTile(
                  icon: CupertinoIcons.sparkles,
                  label: 'AI Powered features',
                  subtitle: 'Enable explanations and language learning tools.',
                  onTap: () => ref.read(premiumEnabledProvider.notifier).state =
                      !ref.read(premiumEnabledProvider),
                  trailing: Switch.adaptive(
                    activeThumbColor: colors.text,
                    activeTrackColor: colors.accent,
                    value: ref.watch(premiumEnabledProvider),
                    onChanged: (enabled) {
                      ref.read(premiumEnabledProvider.notifier).state = enabled;
                    },
                  ),
                ),
                SkinTile(
                  icon: CupertinoIcons.sparkles,
                  label: 'AI provider',
                  trailing: SizedBox(
                    width: MediaQuery.sizeOf(context).width * 0.4,
                    child: NativeMenuButton(
                      label: 'Provider',
                      selected: provider,
                      items: [
                        for (final option in AiProvider.values)
                          NativeMenuItem(option, option.label),
                      ],
                      onSelected: (value) =>
                          ref.read(aiProviderProvider.notifier).state = value,
                    ),
                  ),
                ),
                if (provider == AiProvider.apple) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Runs offline without an API key or per-request charges. Language explanations may be less reliable than cloud models.',
                      style: TextStyle(color: colors.muted, height: 1.5),
                    ),
                  ),
                  SkinTile(
                    icon: CupertinoIcons.info,
                    label: appleAvailability.when(
                      data: (value) => value,
                      loading: () => 'Checking availability…',
                      error: (_, _) => 'Could not check Apple AI.',
                    ),
                    trailing: SkinIconButton(
                      icon: CupertinoIcons.arrow_clockwise,
                      color: colors.muted,
                      tooltip: 'Check again',
                      onPressed: () =>
                          ref.invalidate(appleAiAvailabilityProvider),
                    ),
                  ),
                ] else ...[
                  SkinTile(
                    icon: CupertinoIcons.lock,
                    label: provider == AiProvider.openAi
                        ? 'OpenAI API Key'
                        : 'DeepSeek API Key',
                    subtitle:
                        (provider == AiProvider.openAi
                                ? openAiKey
                                : deepSeekKey)
                            .isEmpty
                        ? 'Not set — tap to add'
                        : 'Set — tap to change',
                    onTap: () => _edit(
                      context,
                      title: '${provider.label} API Key',
                      current: provider == AiProvider.openAi
                          ? openAiKey
                          : deepSeekKey,
                      secret: true,
                      description:
                          'Used only with ${provider == AiProvider.openAi ? 'api.openai.com' : 'api.deepseek.com'}. API usage is billed by the provider.',
                      save: (value) async {
                        await ref
                            .read(credentialStoreProvider)
                            .save(
                              provider == AiProvider.openAi
                                  ? 'openAiApiKey'
                                  : 'deepSeekApiKey',
                              value,
                            );
                        if (provider == AiProvider.openAi) {
                          ref.read(openAiApiKeyProvider.notifier).state = value;
                        } else {
                          ref.read(deepSeekApiKeyProvider.notifier).state =
                              value;
                        }
                      },
                    ),
                  ),
                  SkinTile(
                    icon: CupertinoIcons.gear,
                    label: 'Model',
                    trailing: SizedBox(
                      width: MediaQuery.sizeOf(context).width * 0.4,
                      child: NativeMenuButton(
                        label: 'Model',
                        selected: model,
                        items: [
                          for (final name in models) NativeMenuItem(name, name),
                        ],
                        onSelected: (value) {
                          if (provider == AiProvider.openAi) {
                            ref.read(openAiModelProvider.notifier).state =
                                value;
                          } else {
                            ref.read(deepSeekModelProvider.notifier).state =
                                value;
                          }
                        },
                      ),
                    ),
                  ),
                  SkinButton(
                    style: SkinButtonStyle.plain,
                    onPressed: () => _edit(
                      context,
                      title: 'Custom model',
                      current: model,
                      description:
                          'Enter a model ID supported by ${provider.label}.',
                      save: (value) async {
                        if (value.isEmpty) return;
                        if (provider == AiProvider.openAi) {
                          ref.read(openAiModelProvider.notifier).state = value;
                        } else {
                          ref.read(deepSeekModelProvider.notifier).state =
                              value;
                        }
                      },
                    ),
                    child: const Text('Enter another model ID'),
                  ),
                  if (provider == AiProvider.deepSeek)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Flash is the lower-cost choice. deepseek-flash is the current name for the successor to deepseek-v4-flash.',
                        style: TextStyle(color: colors.muted, height: 1.5),
                      ),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context, {
    required String title,
    required String current,
    required String description,
    required Future<void> Function(String) save,
    bool secret = false,
  }) async {
    final colors = AppColors.of(context);
    final controller = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(title, style: TextStyle(color: colors.text)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(description, style: TextStyle(color: colors.muted)),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                obscureText: secret,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: !secret,
                style: TextStyle(color: colors.text),
                decoration: InputDecoration(
                  labelText: secret ? 'API key' : 'Model ID',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          if (secret && current.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(context).pop(''),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value != null && context.mounted) {
      try {
        await save(value);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not save the API key securely. Try again. The previous key is still active.',
              ),
            ),
          );
        }
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
  }
}
