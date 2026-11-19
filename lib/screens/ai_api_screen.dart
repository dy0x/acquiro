import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/preferences.dart';
import '../models/ai_configuration.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';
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
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (ref.watch(credentialsClearedProvider))
            const Text(
              'Previously saved API keys were removed. Enter them again to use cloud AI.',
            ),
          if (ref.watch(credentialStorageErrorProvider))
            Semantics(
              liveRegion: true,
              child: const Text(
                'Could not open secure storage. Restart the app to try again.',
              ),
            ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'AI Powered features',
              style: TextStyle(color: colors.text),
            ),
            subtitle: Text(
              'Enable explanations and language learning tools.',
              style: TextStyle(color: colors.muted),
            ),
            activeThumbColor: colors.text,
            activeTrackColor: colors.accent,
            value: ref.watch(premiumEnabledProvider),
            onChanged: (enabled) {
              ref.read(premiumEnabledProvider.notifier).state = enabled;
            },
          ),
          const SizedBox(height: 20),
          Text(
            'AI provider',
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<AiProvider>(
            initialValue: provider,
            dropdownColor: colors.surface,
            style: TextStyle(
              color: colors.text,
              fontFamily: 'NotoSansSC',
              fontSize: 15,
            ),
            decoration: const InputDecoration(labelText: 'Provider'),
            items: [
              for (final option in AiProvider.values)
                DropdownMenuItem(value: option, child: Text(option.label)),
            ],
            onChanged: (value) {
              if (value != null) {
                ref.read(aiProviderProvider.notifier).state = value;
              }
            },
          ),
          const SizedBox(height: 16),
          if (provider == AiProvider.apple) ...[
            Text(
              'Runs offline without an API key or per-request charges. Language explanations may be less reliable than cloud models.',
              style: TextStyle(color: colors.muted, height: 1.5),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                appleAvailability.when(
                  data: (value) => value,
                  loading: () => 'Checking availability…',
                  error: (_, _) => 'Could not check Apple AI.',
                ),
                style: TextStyle(color: colors.text),
              ),
              trailing: IconButton(
                tooltip: 'Check again',
                icon: Icon(CupertinoIcons.arrow_clockwise, color: colors.muted),
                onPressed: () => ref.invalidate(appleAiAvailabilityProvider),
              ),
            ),
          ] else ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                provider == AiProvider.openAi
                    ? 'OpenAI API Key'
                    : 'DeepSeek API Key',
                style: TextStyle(color: colors.text),
              ),
              subtitle: Text(
                (provider == AiProvider.openAi ? openAiKey : deepSeekKey)
                        .isEmpty
                    ? 'Not set — tap to add'
                    : 'Set — tap to change',
                style: TextStyle(color: colors.muted),
              ),
              trailing: Icon(CupertinoIcons.chevron_right, color: colors.muted),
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
                    ref.read(deepSeekApiKeyProvider.notifier).state = value;
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('${provider.name}:$model'),
              initialValue: model,
              dropdownColor: colors.surface,
              style: TextStyle(
                color: colors.text,
                fontFamily: 'NotoSansSC',
                fontSize: 15,
              ),
              decoration: const InputDecoration(labelText: 'Model'),
              items: [
                for (final name in models)
                  DropdownMenuItem(value: name, child: Text(name)),
              ],
              onChanged: (value) {
                if (value == null) return;
                if (provider == AiProvider.openAi) {
                  ref.read(openAiModelProvider.notifier).state = value;
                } else {
                  ref.read(deepSeekModelProvider.notifier).state = value;
                }
              },
            ),
            TextButton(
              onPressed: () => _edit(
                context,
                title: 'Custom model',
                current: model,
                description: 'Enter a model ID supported by ${provider.label}.',
                save: (value) async {
                  if (value.isEmpty) return;
                  if (provider == AiProvider.openAi) {
                    ref.read(openAiModelProvider.notifier).state = value;
                  } else {
                    ref.read(deepSeekModelProvider.notifier).state = value;
                  }
                },
              ),
              child: const Text('Enter another model ID'),
            ),
            if (provider == AiProvider.deepSeek)
              Text(
                'Flash is the lower-cost choice. deepseek-flash is the current name for the successor to deepseek-v4-flash.',
                style: TextStyle(color: colors.muted, height: 1.5),
              ),
          ],
        ],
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
