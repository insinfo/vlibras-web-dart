// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Ponte entre a página do player (dentro do iframe) e o widget.
///
/// Port de `src/player/unity/index.js`: instancia o Unity, repassa os
/// comandos recebidos por `postMessage` e devolve os eventos do Unity ao
/// widget no mesmo protocolo do original.
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../core/player/protocol.dart';
import 'unity_interop.dart';

/// Opções da ponte.
class PlayerBridgeOptions {
  /// Id do contêiner do canvas na página do player.
  final String containerId;

  /// Manifesto do build Unity (`playerweb.json`).
  final String manifestUrl;

  /// Origens autorizadas a comandar o player. Vazio aceita qualquer
  /// origem (comportamento do original, que usava `"*"`).
  final Set<String> allowedOrigins;

  const PlayerBridgeOptions({
    this.containerId = 'gameContainer',
    this.manifestUrl = 'playerweb.json',
    this.allowedOrigins = const {},
  });

  /// Lê a configuração da própria página do player:
  /// `<meta name="vlibras-allowed-origins" content="https://a, https://b">`
  /// e `<meta name="vlibras-manifest" content="playerweb.json?v=...">`.
  factory PlayerBridgeOptions.fromDocument() {
    String? meta(String name) => web.document
        .querySelector('meta[name="$name"]')
        ?.getAttribute('content');
    final origins = (meta('vlibras-allowed-origins') ?? '')
        .split(',')
        .map((o) => o.trim())
        .where((o) => o.isNotEmpty)
        .toSet();
    return PlayerBridgeOptions(
      manifestUrl: meta('vlibras-manifest') ?? 'playerweb.json',
      allowedOrigins: origins,
    );
  }
}

/// Liga o Unity e o canal de mensagens. Chamado pelo `main` da página do
/// player.
void runPlayerBridge(
    [PlayerBridgeOptions options = const PlayerBridgeOptions()]) {
  final loader = unityLoader;
  if (loader == null) {
    web.console.error('VLibras: unity-loader.js não foi carregado.'.toJS);
    _post(UnityEvents.onError, 'loader_missing');
    return;
  }

  patchWebGlClearColor();

  final game = loader.instantiate(
    options.containerId,
    options.manifestUrl,
    unityOptions(
      onProgress: (p) => _post(UnityEvents.updateProgress, p),
      compatibilityCheck: (accept, deny) {
        if (loader.systemInfo.hasWebGL) {
          accept();
        } else {
          const msg = 'Seu navegador não suporta WEBGL';
          web.console.error(msg.toJS);
          _post(UnityEvents.onError, 'unsupported');
          deny();
        }
      },
    ),
  );

  web.window.addEventListener(
    'message',
    ((web.MessageEvent e) {
      if (options.allowedOrigins.isNotEmpty &&
          !options.allowedOrigins.contains(e.origin)) {
        return;
      }
      final data = e.data.dartify();
      if (data is! Map) return;
      final type = data['type'];
      if (type == MessageTypes.unity) {
        final object = data['object'];
        final method = data['method'];
        if (object is! String || method is! String) return;
        unitySendMessage(game, object, method, data['params']);
      } else if (type == MessageTypes.mainLoop) {
        final module = game.module;
        if (module == null) return;
        if (data['action'] == 'pause') {
          module.pauseMainLoop();
        } else {
          module.resumeMainLoop();
        }
      }
    }).toJS,
  );

  // Funções globais chamadas pelo código Unity (.jslib).
  exposeUnityCallback(
      'onPlayingStateChange',
      (args) => _post(
          UnityEvents.onPlayingStateChange, args.map((a) => '$a').toList()));
  exposeUnityCallback(
      'CounterGloss', (args) => _post(UnityEvents.counterGloss, args));
  exposeUnityCallback('onLoadPlayer', (_) => _post(UnityEvents.onLoadPlayer));
  exposeUnityCallback('GetAvatar',
      (args) => _post(UnityEvents.getAvatar, args.isEmpty ? null : args.first));
  exposeUnityCallback(
      'FinishWelcome',
      (args) => _post(
          UnityEvents.finishWelcome, args.isEmpty ? null : '${args.first}'));
  exposeUnityCallback('SetFullscreen',
      (args) => game.setFullscreen(args.isEmpty ? null : args.first.jsify()));
}

void _post(String event, [Object? data]) {
  final parent = web.window.parent;
  if (parent == null) return;
  parent.postMessage(
      {'type': MessageTypes.unityEvent, 'event': event, 'data': data}.jsify(),
      '*'.toJS);
}
