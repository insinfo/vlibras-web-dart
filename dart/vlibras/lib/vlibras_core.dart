// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Núcleo do VLibras sem dependência do navegador.
///
/// Tudo aqui roda na VM do Dart: configuração, cliente HTTP do tradutor
/// (sobre um [HttpTransport] trocável), regras de exclusão, gancho
/// `beforeTranslate`, estado e controle do player. A camada de navegador
/// fica em `package:vlibras/vlibras.dart`.
library;

export 'src/core/analytics.dart';
export 'src/core/api_client.dart';
export 'src/core/config.dart';
export 'src/core/dictionary.dart';
export 'src/core/errors.dart';
export 'src/core/events.dart';
export 'src/core/exclusion.dart';
export 'src/core/http.dart';
export 'src/core/persistence.dart';
export 'src/core/player/data.dart';
export 'src/core/player/player_controller.dart';
export 'src/core/player/protocol.dart';
export 'src/core/reactive.dart';
export 'src/core/translation_gate.dart';
export 'src/core/translation_service.dart';
export 'src/core/trie.dart';
export 'src/core/widget_state.dart';
