// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Widget VLibras para páginas web, em Dart (`package:web`).
///
/// Port não oficial do VLibras Widget. Veja o README para o que o pacote
/// envia, para onde e quando, e para as regras de exclusão de conteúdo.
library;

export 'src/web/dom/content_guard.dart' show ElementPredicate;
export 'src/web/fetch_transport.dart' show FetchTransport;
export 'src/web/browser_storage.dart' show BrowserStorage;
export 'src/web/vlibras.dart' show VLibras, VLibrasLifecycle;
export 'vlibras_core.dart';
