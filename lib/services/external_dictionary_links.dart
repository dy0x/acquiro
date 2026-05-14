import '../models/language.dart';
import '../models/reader_selection.dart';

class ExternalDictionaryLink {
  final String label;
  final String url;

  const ExternalDictionaryLink({required this.label, required this.url});
}

List<ExternalDictionaryLink> buildExternalDictionaryLinks(
  ReaderSelection selection,
) {
  final query = Uri.encodeComponent(selection.selectedText);
  if (selection.language == TargetLanguage.chineseCUV) {
    return [
      ExternalDictionaryLink(
        label: 'Wiktionary',
        url: 'https://en.wiktionary.org/wiki/$query',
      ),
      ExternalDictionaryLink(
        label: 'MDBG',
        url:
            'https://www.mdbg.net/chinese/dictionary?page=worddict&wdrst=0&wdqb=$query',
      ),
      ExternalDictionaryLink(
        label: 'Pleco Search',
        url: 'https://www.pleco.com/manual/30200/screen_reader.html',
      ),
    ];
  }

  if (selection.language == TargetLanguage.ancientGreek) {
    return [
      ExternalDictionaryLink(
        label: 'Wiktionary',
        url: 'https://en.wiktionary.org/wiki/$query#Ancient_Greek',
      ),
      ExternalDictionaryLink(
        label: 'Logeion',
        url: 'https://logeion.uchicago.edu/$query',
      ),
      ExternalDictionaryLink(
        label: 'Perseus',
        url: 'https://www.perseus.tufts.edu/hopper/morph?l=$query&la=greek',
      ),
    ];
  }

  return [
    ExternalDictionaryLink(
      label: 'Wiktionary',
      url: 'https://en.wiktionary.org/wiki/$query#Latin',
    ),
    ExternalDictionaryLink(
      label: 'Lewis & Short',
      url: 'https://www.perseus.tufts.edu/hopper/morph?l=$query&la=la',
    ),
    ExternalDictionaryLink(
      label: 'Logeion',
      url: 'https://logeion.uchicago.edu/$query',
    ),
  ];
}
