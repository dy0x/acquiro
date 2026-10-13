String normalizeGreek(String input) {
  var normalized = input.trim().toLowerCase();
  normalized = normalized.replaceAll(RegExp('[Ͱ]'), 'ͱ');
  normalized = normalized.replaceAll(RegExp('[Ͳ]'), 'ͳ');
  normalized = normalized.replaceAll(RegExp('[ʹ]'), 'ʹ');
  normalized = normalized.replaceAll(RegExp('[Ͷ]'), 'ͷ');
  normalized = normalized.replaceAll(RegExp('[;]'), ';');
  normalized = normalized.replaceAll(RegExp('[Ϳ]'), 'ϳ');
  normalized = normalized.replaceAll(RegExp('[΅῁῭΅]'), '¨');
  normalized = normalized.replaceAll(
    RegExp('[ΆΑάἀἁἂἃἄἅἆἇἈἉἊἋἌἍἎἏὰάᾀᾁᾂᾃᾄᾅᾆᾇᾈᾉᾊᾋᾌᾍᾎᾏᾰᾱᾲᾳᾴᾶᾷᾸᾹᾺΆᾼ]'),
    'α',
  );
  normalized = normalized.replaceAll(RegExp('[·]'), '·');
  normalized = normalized.replaceAll(RegExp('[ΈΕέἐἑἒἓἔἕἘἙἚἛἜἝὲέῈΈ]'), 'ε');
  normalized = normalized.replaceAll(
    RegExp('[ΉΗήἠἡἢἣἤἥἦἧἨἩἪἫἬἭἮἯὴήᾐᾑᾒᾓᾔᾕᾖᾗᾘᾙᾚᾛᾜᾝᾞᾟῂῃῄῆῇῊΉῌ]'),
    'η',
  );
  normalized = normalized.replaceAll(
    RegExp('[ΊΐΙΪίϊἰἱἲἳἴἵἶἷἸἹἺἻἼἽἾἿὶίιῐῑῒΐῖῗῘῙῚΊ]'),
    'ι',
  );
  normalized = normalized.replaceAll(RegExp('[ΌΟόὀὁὂὃὄὅὈὉὊὋὌὍὸόῸΌ]'), 'ο');
  normalized = normalized.replaceAll(
    RegExp('[ΎΥΫΰϋύὐὑὒὓὔὕὖὗὙὛὝὟὺύῠῡῢΰῦῧῨῩῪΎ]'),
    'υ',
  );
  normalized = normalized.replaceAll(
    RegExp('[ΏΩώὠὡὢὣὤὥὦὧὨὩὪὫὬὭὮὯὼώᾠᾡᾢᾣᾤᾥᾦᾧᾨᾩᾪᾫᾬᾭᾮᾯῲῳῴῶῷῺΏῼ]'),
    'ω',
  );
  normalized = normalized.replaceAll(RegExp('[Β]'), 'β');
  normalized = normalized.replaceAll(RegExp('[Γ]'), 'γ');
  normalized = normalized.replaceAll(RegExp('[Δ]'), 'δ');
  normalized = normalized.replaceAll(RegExp('[Ζ]'), 'ζ');
  normalized = normalized.replaceAll(RegExp('[Θϴ]'), 'θ');
  normalized = normalized.replaceAll(RegExp('[Κ]'), 'κ');
  normalized = normalized.replaceAll(RegExp('[Λ]'), 'λ');
  normalized = normalized.replaceAll(RegExp('[Μ]'), 'μ');
  normalized = normalized.replaceAll(RegExp('[Ν]'), 'ν');
  normalized = normalized.replaceAll(RegExp('[Ξ]'), 'ξ');
  normalized = normalized.replaceAll(RegExp('[Π]'), 'π');
  normalized = normalized.replaceAll(RegExp('[ΡῤῥῬ]'), 'ρ');
  normalized = normalized.replaceAll(RegExp('[Σς]'), 'σ');
  normalized = normalized.replaceAll(RegExp('[Τ]'), 'τ');
  normalized = normalized.replaceAll(RegExp('[Φ]'), 'φ');
  normalized = normalized.replaceAll(RegExp('[Χ]'), 'χ');
  normalized = normalized.replaceAll(RegExp('[Ψ]'), 'ψ');
  normalized = normalized.replaceAll(RegExp('[Ϗ]'), 'ϗ');
  normalized = normalized.replaceAll(RegExp('[ϓϔ]'), 'ϒ');
  normalized = normalized.replaceAll(RegExp('[Ϙ]'), 'ϙ');
  normalized = normalized.replaceAll(RegExp('[Ϛ]'), 'ϛ');
  normalized = normalized.replaceAll(RegExp('[Ϝ]'), 'ϝ');
  normalized = normalized.replaceAll(RegExp('[Ϟ]'), 'ϟ');
  normalized = normalized.replaceAll(RegExp('[Ϡ]'), 'ϡ');
  normalized = normalized.replaceAll(RegExp('[Ϣ]'), 'ϣ');
  normalized = normalized.replaceAll(RegExp('[Ϥ]'), 'ϥ');
  normalized = normalized.replaceAll(RegExp('[Ϧ]'), 'ϧ');
  normalized = normalized.replaceAll(RegExp('[Ϩ]'), 'ϩ');
  normalized = normalized.replaceAll(RegExp('[Ϫ]'), 'ϫ');
  normalized = normalized.replaceAll(RegExp('[Ϭ]'), 'ϭ');
  normalized = normalized.replaceAll(RegExp('[Ϯ]'), 'ϯ');
  normalized = normalized.replaceAll(RegExp('[Ϸ]'), 'ϸ');
  normalized = normalized.replaceAll(RegExp('[Ϲ]'), 'ϲ');
  normalized = normalized.replaceAll(RegExp('[Ϻ]'), 'ϻ');
  normalized = normalized.replaceAll(RegExp('[Ͻ]'), 'ͻ');
  normalized = normalized.replaceAll(RegExp('[Ͼ]'), 'ͼ');
  normalized = normalized.replaceAll(RegExp('[Ͽ]'), 'ͽ');
  normalized = normalized.replaceAll(RegExp('[῍῎῏]'), '᾿');
  normalized = normalized.replaceAll(RegExp('[῝῞῟]'), '῾');
  normalized = normalized.replaceAll(RegExp('[`]'), '`');
  normalized = normalized.replaceAll(RegExp('[´]'), '´');
  return normalized.replaceAll(RegExp(r'[\u0300-\u036f]'), '');
}
