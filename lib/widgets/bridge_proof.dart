import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/native_form_sheet.dart';

// Temporary, debug builds only: exercises NativeFormSheet from More before a
// real sheet depends on it (slice 12, step A2). Remove after the slice 12
// proofs and cutovers finish.

/// Opens a form with one row of each type. Its status row alternates between
/// a failed and a successful two-second "preparation".
Future<void> showBridgeProof(BuildContext context) async {
  var size = 20;
  var toggle = false;
  var mode = 'fast';
  var busy = false;
  var attempts = 0;
  String status = 'Not prepared.';
  var error = false;
  Timer? timer;

  List<NativeFormSection> sections() => [
    NativeFormSection(
      header: 'Controls',
      footer: 'Each change is sent to Flutter, which pushes the rows back.',
      rows: [
        NativeFormStepper(
          id: 'size',
          title: 'Font size',
          symbol: 'textformat.size',
          value: size,
          min: 14,
          max: 32,
          step: 2,
        ),
        NativeFormToggle(
          id: 'toggle',
          title: 'Toggle',
          symbol: 'switch.2',
          value: toggle,
        ),
        NativeFormMenu(
          id: 'mode',
          title: 'Mode',
          subtitle: 'A pop-up menu row with a subtitle.',
          symbol: 'globe',
          options: const [
            NativeFormOption('fast', 'Fast'),
            NativeFormOption('fluent', 'Fluent'),
          ],
          selected: mode,
        ),
      ],
    ),
    NativeFormSection(
      header: 'Status',
      rows: [
        NativeFormStatus(
          id: 'status',
          title: busy ? 'Preparing…' : status,
          busy: busy,
          error: error,
          actionTitle: busy ? 'Preparing…' : (error ? 'Retry' : 'Prepare'),
        ),
      ],
    ),
    NativeFormSection(
      header: 'Echo',
      rows: [
        NativeFormStatus(
          id: 'echo',
          title: 'Flutter has size $size, toggle $toggle, mode $mode.',
        ),
      ],
    ),
  ];

  void push() => unawaited(NativeFormSheet.update(sections()));

  final result = await NativeFormSheet.show(
    context,
    title: 'Bridge proof',
    sections: sections(),
    onEvent: (event) {
      switch (event) {
        case NativeFormChanged(id: 'size', value: final int value):
          size = value;
        case NativeFormChanged(id: 'toggle', value: final bool value):
          toggle = value;
        case NativeFormChanged(id: 'mode', value: final String value):
          mode = value;
        case NativeFormAction(id: 'status') when !busy:
          busy = true;
          error = false;
          timer = Timer(const Duration(seconds: 2), () {
            busy = false;
            error = (attempts++).isEven;
            status = error ? 'Preparation failed. Retry.' : 'Ready.';
            push();
          });
        default:
          return;
      }
      push();
    },
  );
  timer?.cancel();
  if (result case NativeFormFailed(:final code) when context.mounted) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text('Bridge proof failed: $code')));
  }
}
