// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'package:vlibras/player_bridge.dart';

/// Ponto de entrada da página do player (`unity/index.html`).
void main() => runPlayerBridge(PlayerBridgeOptions.fromDocument());
