// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Ponte que roda **dentro** do iframe do player Unity.
///
/// Não importe esta biblioteca na aplicação: ela é o ponto de entrada de
/// `web/unity/vlibras_player_bridge.dart`, compilado à parte pelo
/// `tool/build_assets.dart`.
library;

export 'src/bridge/player_bridge.dart'
    show PlayerBridgeOptions, runPlayerBridge;
