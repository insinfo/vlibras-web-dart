// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../core/config.dart';
import '../../core/http.dart';
import '../../core/player/player_controller.dart';
import '../../core/player/protocol.dart';
import '../../core/reactive.dart';
import '../dom/listeners.dart';

/// Janela de outro realm (o documento do iframe) vista só como `JSAny`.
///
/// Tipar `contentWindow` ou `MessageEvent.source` como `Window` faz o
/// dart2js conferir o tipo, e um objeto de outro realm reprova nessa
/// checagem (`type '...' is not a subtype of type '...'`). Aqui não há cast
/// nenhum: o valor é guardado e comparado como veio do navegador.
extension type _ForeignWindow(JSAny _) {
  external void postMessage(JSAny? message, JSString targetOrigin);
}

/// Resultado da sondagem do servidor do player.
enum PlayerProbeResult { ok, unavailable, unknown }

/// Iframe do player Unity (port de `src/player/index.tsx`,
/// `use-player-iframe-src.ts` e `providers/events.tsx`).
///
/// O player roda isolado no próprio documento: `dispose` remove o iframe e,
/// com ele, toda a instância do Unity, o WebGL e os scripts carregados lá
/// dentro. Nenhum `<script>` do Unity entra no documento da página.
class PlayerFrame {
  static const maxLoadRetries = 5;
  static const probeRetry = Duration(seconds: 1);
  static const stuckLoadBase = Duration(seconds: 8);
  static const stuckLoadMax = Duration(seconds: 30);
  static const probeTimeout = Duration(seconds: 5);

  final VLibrasConfig config;
  final PlayerController controller;
  final ListenerRegistry registry;
  final HttpTransport transport;

  final web.HTMLIFrameElement element;
  final Disposables _d = Disposables();

  /// Recursos da tentativa de carregamento atual (timers de nova tentativa).
  Disposables? _attempt;
  int _retryCount = 0;
  bool _disposed = false;

  PlayerFrame({
    required this.config,
    required this.controller,
    required this.registry,
    required this.transport,
  }) : element = web.HTMLIFrameElement() {
    element
      ..tabIndex = -1
      ..title = 'vlibras-player'
      ..setAttribute(
          'sandbox', 'allow-scripts allow-same-origin allow-pointer-lock')
      ..referrerPolicy = 'no-referrer'
      ..style.border = 'none'
      ..style.overflow = 'hidden'
      ..style.opacity = '0';

    _d.add(registry.on<web.MessageEvent>(web.window, 'message', _onMessage));
    _d.watch([controller.state.isLoaded], () {
      element.style.opacity = controller.state.isLoaded.value ? '1' : '0';
    });
  }

  /// Origem esperada do player, usada como `targetOrigin` do `postMessage`.
  String get targetOrigin {
    final url = Uri.base.resolveUri(config.resolvedPlayerUrl);
    if (url.scheme != 'http' && url.scheme != 'https') return '*';
    return url.origin;
  }

  /// URL do iframe com a versão e o contador de tentativas.
  Uri playerSrc(int retry) {
    final base = config.resolvedPlayerUrl;
    return base.replace(queryParameters: {
      ...base.queryParameters,
      'v': config.assetsVersion,
      if (retry > 0) 'retry': '$retry',
    });
  }

  /// Começa a carregar o player.
  void load() {
    if (_disposed) return;
    _startAttempt();
  }

  /// Recomeça do zero (botão "Tentar novamente").
  void retry() {
    controller.state.isBroken.value = false;
    _retryCount = 0;
    element.removeAttribute('src');
    _startAttempt();
  }

  void _startAttempt() {
    _attempt?.dispose();
    _attempt = null;
    if (_disposed) return;
    if (_retryCount >= maxLoadRetries) {
      controller.state.isBroken.value = true;
      return;
    }
    final attempt = Disposables();
    _attempt = attempt;
    final url = playerSrc(_retryCount);

    unawaited(probe(url).then((result) async {
      if (attempt.isDisposed || _disposed) return;
      if (result == PlayerProbeResult.unavailable) {
        attempt.add(registry.timer(probeRetry, () {
          _retryCount++;
          _startAttempt();
        }));
        return;
      }
      element.src = url.toString();
      // Sem `on_load_player` nem progresso dentro do prazo, assume que
      // travou (um 503 que o CORS não deixou ler, por exemplo) e tenta de
      // novo. Diferente do original, cada `update_progress` rearma o prazo:
      // em máquina lenta (ou WebGL por software) o Unity passa dos 8 s
      // carregando, e recarregar o iframe só recomeçaria do zero.
      final wait = backoff(_retryCount, stuckLoadBase, stuckLoadMax);
      Unsubscribe? stuck;
      void arm() {
        stuck?.call();
        stuck = registry.timer(wait, () {
          if (controller.state.isLoaded.value) return;
          _retryCount++;
          _startAttempt();
        });
      }

      arm();
      attempt
        ..add(() => stuck?.call())
        ..watch([controller.state.progress], arm, immediate: false);
    }));
  }

  /// Port de `probePlayerAvailability`: `HEAD` na página do player. Só um
  /// 5xx lido de verdade conta como indisponível; erro de rede/CORS é
  /// inconclusivo e deixa o iframe tentar.
  Future<PlayerProbeResult> probe(Uri url) async {
    try {
      final r = await transport.send(HttpRequestData(
          method: 'HEAD',
          uri: Uri.base.resolveUri(url),
          timeout: probeTimeout));
      return r.status >= 500
          ? PlayerProbeResult.unavailable
          : PlayerProbeResult.ok;
    } catch (_) {
      return PlayerProbeResult.unknown;
    }
  }

  /// Envia um comando ao Unity.
  void send(UnityCommand command) => _post(command.toMessage());

  /// Pausa ou retoma o laço principal do Unity (extensão do protocolo; a
  /// ponte oficial ignora a mensagem).
  void setMainLoopRunning(bool running) => _post({
        'type': MessageTypes.mainLoop,
        'action': running ? 'resume' : 'pause',
      });

  void _post(Map<String, Object?> message) {
    if (_disposed) return;
    final win = _childWindow;
    if (win == null) return;
    try {
      _ForeignWindow(win).postMessage(message.jsify(), targetOrigin.toJS);
    } catch (_) {
      // Janela do iframe navegando ou já descarregada.
    }
  }

  JSAny? get _childWindow =>
      (element as JSObject).getProperty<JSAny?>('contentWindow'.toJS);

  void _onMessage(web.MessageEvent event) {
    if (_disposed) return;
    final source = (event as JSObject).getProperty<JSAny?>('source'.toJS);
    final win = _childWindow;
    if (source == null || win == null || !source.strictEquals(win).toDart) {
      return;
    }
    final parsed = PlayerEvent.parse(event.data.dartify());
    if (parsed != null) controller.handleEvent(parsed);
  }

  /// Remove o iframe e para tudo. O `about:blank` antes da remoção faz o
  /// navegador descarregar o Unity imediatamente.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _attempt?.dispose();
    _d.dispose();
    try {
      element.src = 'about:blank';
    } catch (_) {}
    element.remove();
  }
}
