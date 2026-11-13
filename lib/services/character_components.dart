import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final characterComponentsProvider = FutureProvider<CharacterComponents>((
  ref,
) async {
  return CharacterComponents.parse(
    await rootBundle.loadString(
      'assets/data/character_components/dictionary.txt',
    ),
  );
});

bool isHan(int rune) =>
    (rune >= 0x3400 && rune <= 0x4dbf) ||
    (rune >= 0x4e00 && rune <= 0x9fff) ||
    (rune >= 0xf900 && rune <= 0xfaff) ||
    (rune >= 0x20000 && rune <= 0x323af);

List<String> selectedHan(String text) =>
    text.runes.where(isHan).map(String.fromCharCode).toList();

class CharacterParts {
  final String radical;
  final String structure;
  final List<String> parts;
  final bool partial;

  const CharacterParts(this.radical, this.structure, this.parts, this.partial);

  /// Validates the prefix tree before exposing any parts. Never expands records
  /// recursively: source structures can contain the original character.
  static CharacterParts? parse(String radical, String ids) {
    final runes = ids.runes.toList();
    var cursor = 0;
    final leaves = <String>[];
    var partial = false;
    bool consume(int depth) {
      if (cursor >= runes.length || depth > 32) return false;
      final rune = runes[cursor++];
      if (rune >= 0x2ff0 && rune <= 0x2ffb) {
        final arity = rune == 0x2ff2 || rune == 0x2ff3 ? 3 : 2;
        for (var i = 0; i < arity; i++) {
          if (!consume(depth + 1)) return false;
        }
        return true;
      }
      if (rune == 0xff1f) {
        partial = true;
      } else if (!isHan(rune) &&
          !(rune >= 0x2e80 && rune <= 0x2fdf) &&
          rune != 0x3007 &&
          !(rune >= 0x31c0 && rune <= 0x31ef)) {
        return false;
      }
      leaves.add(String.fromCharCode(rune));
      return true;
    }

    if (!consume(0) || cursor != runes.length || ids == '？') return null;
    return CharacterParts(radical, ids, List.unmodifiable(leaves), partial);
  }
}

class CharacterComponents {
  final Map<String, CharacterParts?> _records;
  final Map<String, String> _radicals;
  CharacterComponents._(this._records, this._radicals);

  factory CharacterComponents.parse(String source) {
    final records = <String, CharacterParts?>{};
    final radicals = <String, String>{};
    for (final line in const LineSplitter().convert(source)) {
      if (line.trim().isEmpty) continue;
      final record = jsonDecode(line) as Map<String, dynamic>;
      radicals[record['character'] as String] = record['radical'] as String;
      records[record['character'] as String] = CharacterParts.parse(
        record['radical'] as String,
        record['decomposition'] as String,
      );
    }
    return CharacterComponents._(records, radicals);
  }

  CharacterParts? lookup(String character) => _records[character];
  String? radical(String character) => _radicals[character];
}
