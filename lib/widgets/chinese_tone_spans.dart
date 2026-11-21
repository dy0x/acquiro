import 'package:material_ui/material_ui.dart';

import '../models/dictionary_entry.dart';
import '../services/chinese_tones.dart';
import '../theme/app_theme.dart';

final _hanCharacter = RegExp(r'^\p{Script=Han}$', unicode: true);

TextSpan chineseToneSpan({
  required String text,
  required DictionaryEntry? entry,
  required AppColors colors,
}) {
  if (entry == null) return TextSpan(text: text);
  final characters = text.runes.map(String.fromCharCode).toList();
  final count = characters.where(_hanCharacter.hasMatch).length;
  final tones = ChineseTones.forReading(entry.reading, count);
  if (tones == null) return TextSpan(text: text);
  var index = 0;
  return TextSpan(
    children: [
      for (final character in characters)
        TextSpan(
          text: character,
          style: _hanCharacter.hasMatch(character)
              ? TextStyle(color: colors.toneColor(tones[index++]))
              : null,
        ),
    ],
  );
}
