// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Lógica pura do dicionário (`src/widget/screens/dictionary/lib`).
library;

/// Ícones das categorias por id (`categoryIcons`).
const categoryIcons = <int, String>{
  3: 'categories/measures',
  2: 'categories/numbers',
  4: 'categories/verbs',
  5: 'categories/alphabet',
  6: 'categories/foods',
  17: 'categories/machines',
  11: 'categories/feelings',
  19: 'categories/health',
  12: 'categories/body',
  13: 'categories/animals',
  18: 'categories/locations',
  24: 'categories/jobs',
  8: 'categories/countries',
  27: 'categories/sports',
  26: 'categories/family',
  25: 'categories/nature',
  21: 'categories/art',
  15: 'categories/economy',
  22: 'categories/education',
  16: 'categories/people',
  7: 'categories/religion',
  23: 'categories/fashion',
  10: 'categories/politics',
  20: 'categories/communication',
  9: 'categories/technology',
  14: 'categories/adjective',
};

final alphabet = <String>['#', ...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')];

const prefixMap = <String, String>{
  '1S_': 'EU',
  '2S_': 'VOCÊ',
  '3S_': 'ELE(A)',
  '1P_': 'NÓS',
  '2P_': 'VOCÊS',
  '3P_': 'ELES(AS)',
};

const suffixMap = <String, String>{
  '_1S': 'MIM',
  '_2S': 'VOCÊ',
  '_3S': 'ELE(A)',
  '_1P': 'NÓS',
  '_2P': 'VOCÊS',
  '_3P': 'ELES(AS)',
};

final conjugationOrder = <String>[
  for (final from in ['EU', 'VOCÊ', 'ELE(A)', 'NÓS', 'VOCÊS', 'ELES(AS)'])
    for (final to in ['MIM', 'VOCÊ', 'ELE(A)', 'NÓS', 'VOCÊS', 'ELES(AS)'])
      '$from PARA $to',
];

final verbRegex = RegExp(r'^(1S_|2S_|3S_|1P_|2P_|3P_)?'
    r'([A-ZÇÕÂÊÍÓÚ]+(?:_(?![123][SP])[A-ZÇÕÂÊÍÓÚ]+)*)'
    r'(_1S|_2S|_3S|_1P|_2P|_3P)?$');

/// Grupo de sinais de uma letra.
class LetterGroup {
  final String letter;
  final List<String> items;
  const LetterGroup(this.letter, this.items);
}

/// Agrupa por letra inicial; dígitos vão para `#` (`groupByAlphabet`).
List<LetterGroup> groupByAlphabet(List<String> words) {
  final grouped = <String, List<String>>{};
  for (final word in words) {
    final raw = word.trim();
    if (raw.isEmpty) continue;
    var first = raw[0].toUpperCase();
    if (RegExp(r'[0-9]').hasMatch(first)) first = '#';
    grouped.putIfAbsent(first, () => []).add(word);
  }
  for (final list in grouped.values) {
    list.sort(_localeCompare);
  }
  return [
    for (final letter in alphabet)
      if (grouped[letter]?.isNotEmpty ?? false)
        LetterGroup(letter, grouped[letter]!),
  ];
}

/// Aproxima o `localeCompare` do JS para o português: compara sem acento e
/// usa a forma original só para desempatar.
int _localeCompare(String a, String b) {
  final c = _fold(a).compareTo(_fold(b));
  return c != 0 ? c : a.compareTo(b);
}

const _accents = {
  'Á': 'A', 'À': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', //
  'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E',
  'Í': 'I', 'Ì': 'I', 'Î': 'I', 'Ï': 'I',
  'Ó': 'O', 'Ò': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
  'Ú': 'U', 'Ù': 'U', 'Û': 'U', 'Ü': 'U',
  'Ç': 'C', 'Ñ': 'N',
};

String _fold(String s) {
  final upper = s.toUpperCase();
  final b = StringBuffer();
  for (final ch in upper.split('')) {
    b.write(_accents[ch] ?? ch);
  }
  // Pontuação e sublinhado antes das letras, como no ICU.
  return b.toString().replaceAll(RegExp(r'[_&\-]'), ' ');
}

/// Sinal base e suas variações de desambiguação (`groupByBase`).
class SignGroup {
  final String base;
  final List<String> variants;
  bool hasBase;
  SignGroup(this.base, this.variants, this.hasBase);
}

List<SignGroup> groupByBase(List<String> signs) {
  final map = <String, SignGroup>{};
  for (final sign in signs) {
    final base = sign.contains('&') ? sign.split('&').first : sign;
    final group = map.putIfAbsent(base, () => SignGroup(base, [], false));
    if (sign.contains('&')) {
      group.variants.add(sign);
    } else {
      group.hasBase = true;
    }
  }
  return map.values.toList();
}

/// Conjugação de um verbo.
class VerbConjugation {
  final String original;
  final String prefix;
  final String suffix;
  final String transformed;
  const VerbConjugation({
    required this.original,
    required this.prefix,
    required this.suffix,
    required this.transformed,
  });
}

class VerbGroup {
  final List<VerbConjugation> conjugation = [];
  final List<String> desambiguation = [];
}

/// Agrupa verbos por forma base (`groupVerbs`), em ordem alfabética.
Map<String, VerbGroup> groupVerbs(List<String> signs) {
  final acc = <String, VerbGroup>{};
  for (final sign in signs) {
    final match = verbRegex.firstMatch(sign);
    final baseVerb = sign.contains('&')
        ? sign.split('&').first
        : (match?.group(2) ?? sign);
    acc.putIfAbsent(baseVerb, VerbGroup.new);

    if (sign.contains('&')) {
      acc[baseVerb]!.desambiguation.add(sign);
      continue;
    }
    if (match == null) continue;
    final prefix = match.group(1) ?? '';
    final verb = match.group(2)!;
    final suffix = match.group(3) ?? '';
    final prefixText = prefixMap[prefix] ?? '';
    final suffixText = suffixMap[suffix] ?? '';
    final group = acc.putIfAbsent(verb, VerbGroup.new);
    if (prefixText.isNotEmpty && suffixText.isNotEmpty) {
      group.conjugation.add(VerbConjugation(
        original: sign,
        transformed: '$prefixText PARA $suffixText',
        prefix: prefixText,
        suffix: suffixText,
      ));
    } else {
      // Infinitivo ou forma sem conjugação vai para o início.
      group.conjugation.insert(
          0,
          VerbConjugation(
            original: sign,
            transformed: sign,
            prefix: prefixText,
            suffix: suffixText,
          ));
    }
  }
  for (final group in acc.values) {
    _stableSort(
        group.conjugation,
        (a, b) => conjugationOrder
            .indexOf(a.transformed)
            .compareTo(conjugationOrder.indexOf(b.transformed)));
  }
  final keys = acc.keys.toList()..sort(_localeCompare);
  return {for (final k in keys) k: acc[k]!};
}

/// `Array.prototype.sort` é estável; `List.sort` do Dart não garante isso.
void _stableSort<T>(List<T> list, int Function(T a, T b) compare) {
  final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
  indexed.sort((x, y) {
    final c = compare(x.$2, y.$2);
    return c != 0 ? c : x.$1.compareTo(y.$1);
  });
  for (var i = 0; i < list.length; i++) {
    list[i] = indexed[i].$2;
  }
}
