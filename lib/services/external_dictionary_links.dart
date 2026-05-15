import '../models/language.dart';
import '../models/reader_selection.dart';

class ExternalDictionaryLink {
  final String label;
  final Uri uri;
  final Uri? fallbackUri;
  final String? subtitle;

  const ExternalDictionaryLink({
    required this.label,
    required this.uri,
    this.fallbackUri,
    this.subtitle,
  });
}

List<ExternalDictionaryLink> buildExternalDictionaryLinks(
  ReaderSelection selection,
) {
  final query = Uri.encodeComponent(selection.selectedText);
  if (selection.language == TargetLanguage.chineseCUV) {
    return [
      ExternalDictionaryLink(
        label: 'Wiktionary',
        uri: Uri.parse('https://en.wiktionary.org/wiki/$query'),
      ),
      ExternalDictionaryLink(
        label: 'MDBG',
        uri: Uri.parse(
          'https://www.mdbg.net/chinese/dictionary?page=worddict&wdrst=0&wdqb=$query',
        ),
      ),
      ExternalDictionaryLink(
        label: 'Pleco',
        uri: Uri.parse('plecoapi://x-callback-url/s?q=$query'),
        fallbackUri: Uri.parse(
          'https://www.mdbg.net/chinese/dictionary?page=worddict&wdrst=0&wdqb=$query',
        ),
        subtitle: 'Open in Pleco',
      ),
    ];
  }

  if (selection.language == TargetLanguage.ancientGreek) {
    return [
      ExternalDictionaryLink(
        label: 'Wiktionary',
        uri: Uri.parse('https://en.wiktionary.org/wiki/$query#Ancient_Greek'),
      ),
      ExternalDictionaryLink(
        label: 'Logeion',
        uri: Uri.parse('https://logeion.uchicago.edu/$query'),
      ),
      ExternalDictionaryLink(
        label: 'Perseus',
        uri: Uri.parse(
          'https://www.perseus.tufts.edu/hopper/morph?l=$query&la=greek',
        ),
      ),
    ];
  }

  return [
    ExternalDictionaryLink(
      label: 'Wiktionary',
      uri: Uri.parse('https://en.wiktionary.org/wiki/$query#Latin'),
    ),
    ExternalDictionaryLink(
      label: 'Lewis & Short',
      uri: Uri.parse(
        'https://www.perseus.tufts.edu/hopper/morph?l=$query&la=la',
      ),
    ),
    ExternalDictionaryLink(
      label: 'Logeion',
      uri: Uri.parse('https://logeion.uchicago.edu/$query'),
    ),
  ];
}
