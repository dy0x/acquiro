import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// Native sheet preview (disposable). Asks iOS to present the Saved verses
// list as a SwiftUI sheet. Delete with NativeSheetPlugin.swift and the proof
// screen group.

class NativeSheetVerse {
  final String id;
  final String reference;
  final String text;

  const NativeSheetVerse({
    required this.id,
    required this.reference,
    required this.text,
  });

  Map<String, Object> toMap() => {
    'id': id,
    'reference': reference,
    'text': text,
  };
}

sealed class NativeSheetResult {
  const NativeSheetResult();
}

class NativeSheetOpened extends NativeSheetResult {
  final String id;
  const NativeSheetOpened(this.id);

  @override
  String toString() => 'open "$id"';
}

class NativeSheetDismissed extends NativeSheetResult {
  const NativeSheetDismissed();

  @override
  String toString() => 'dismissed';
}

class NativeSheetError extends NativeSheetResult {
  final String code;
  final String? detail;
  const NativeSheetError(this.code, {this.detail});

  @override
  String toString() => 'error "$code"${detail == null ? '' : ' ($detail)'}';
}

class NativeSheetPreview {
  static const _channel = MethodChannel('acquiro/native-sheet');

  const NativeSheetPreview();

  static bool get supported => defaultTargetPlatform == TargetPlatform.iOS;

  /// Shows the sheet and completes when it closes. [onDelete] runs as soon
  /// as a row is swiped away, while the sheet stays open.
  Future<NativeSheetResult> showSavedVerses({
    required String title,
    required List<NativeSheetVerse> verses,
    required bool dark,
    required int tint,
    required void Function(String id) onDelete,
  }) async {
    if (!supported) return const NativeSheetError('unsupported');
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      if (call.method == 'delete' && args is Map && args['id'] is String) {
        onDelete(args['id'] as String);
      }
    });
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        'showSavedVerses',
        {
          'title': title,
          'verses': [for (final v in verses) v.toMap()],
          'dark': dark,
          'tint': tint,
        },
      );
      final error = map?['error'];
      if (error is String) return NativeSheetError(error);
      final id = map?['id'];
      if (map?['action'] == 'open' && id is String) {
        return NativeSheetOpened(id);
      }
      return const NativeSheetDismissed();
    } on PlatformException catch (e) {
      return NativeSheetError(e.code, detail: e.message);
    } on MissingPluginException catch (e) {
      return NativeSheetError('missing-plugin', detail: e.message);
    }
  }
}
