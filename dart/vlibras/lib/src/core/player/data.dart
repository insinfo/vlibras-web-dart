// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'protocol.dart';

/// Região de regionalismo (`src/common/data/regionalism.ts`).
class Region {
  final String name;
  final String abbreviation;
  const Region(this.name, this.abbreviation);

  /// Caminho da bandeira relativo a `assets/`.
  String get flag => 'images/flags/$abbreviation.webp';

  static Region? byAbbreviation(String? abbr) {
    for (final r in regions) {
      if (r.abbreviation == abbr) return r;
    }
    return null;
  }
}

const regions = <Region>[
  Region('BR - Padrão Nacional', 'BR'),
  Region('Acre', 'AC'),
  Region('Alagoas', 'AL'),
  Region('Amapá', 'AP'),
  Region('Amazonas', 'AM'),
  Region('Bahia', 'BA'),
  Region('Ceará', 'CE'),
  Region('Distrito Federal', 'DF'),
  Region('Espirito Santo', 'ES'),
  Region('Goiás', 'GO'),
  Region('Maranhão', 'MA'),
  Region('Mato Grosso', 'MT'),
  Region('Mato Grosso do Sul', 'MS'),
  Region('Minas Gerais', 'MG'),
  Region('Pará', 'PA'),
  Region('Paraíba', 'PB'),
  Region('Paraná', 'PR'),
  Region('Pernambuco', 'PE'),
  Region('Piaui', 'PI'),
  Region('Rio de Janeiro', 'RJ'),
  Region('Rio Grande do Norte', 'RN'),
  Region('Rio Grande do Sul', 'RS'),
  Region('Rondônia', 'RO'),
  Region('Roraima', 'RR'),
  Region('Santa Catarina', 'SC'),
  Region('São Paulo', 'SP'),
  Region('Sergipe', 'SE'),
  Region('Tocantins', 'TO'),
];

/// Emoção aplicável ao avatar (`src/player/data/emotions.ts`).
enum Emotion {
  normal('Padrão', UnityMethods.applyDefaultEmotion, 'emotions/default'),
  happy('Feliz', UnityMethods.applyHappyEmotion, 'emotions/happy'),
  sad('Triste', UnityMethods.applySadEmotion, 'emotions/sad'),
  angry('Raiva', UnityMethods.applyAngryEmotion, 'emotions/angry'),
  disgust('Nojo', UnityMethods.applyDisgustEmotion, 'emotions/disgust'),
  fear('Medo', UnityMethods.applyFearEmotion, 'emotions/fear'),
  surprise('Surpresa', UnityMethods.applySurpriseEmotion, 'emotions/surprise'),
  upset('Chateado', UnityMethods.applyUpsetEmotion, 'emotions/upset');

  final String label;
  final String action;
  final String icon;
  const Emotion(this.label, this.action, this.icon);

  /// Intensidade padrão do original.
  int get intensity => 2;
}

/// Velocidades oferecidas no menu.
const playerSpeeds = <double>[2.5, 2, 1.5, 1, 0.5];
