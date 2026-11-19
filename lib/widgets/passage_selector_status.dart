import 'package:material_ui/material_ui.dart';

import 'platform_skin.dart';

/// Keeps the current selector route and its back button available during reloads.
class PassageSelectorStatus extends StatelessWidget {
  final String title;
  final String? message;
  final VoidCallback? onRetry;

  const PassageSelectorStatus({
    super.key,
    required this.title,
    this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message == null)
                Semantics(
                  label: 'Loading passage',
                  child: const SkinSpinner(size: 28),
                )
              else
                Text(message!, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                SkinButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
