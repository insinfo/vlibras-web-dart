// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

import 'package:web/web.dart' as web;

import '../core/analytics.dart';
import '../core/api_client.dart';
import '../core/config.dart';
import '../core/events.dart';
import '../core/http.dart';
import '../core/persistence.dart';
import '../core/player/player_controller.dart';
import '../core/reactive.dart';
import '../core/translation_gate.dart';
import '../core/translation_service.dart';
import '../core/widget_state.dart';
import 'app_context.dart';
import 'browser_storage.dart';
import 'capture/text_capture.dart';
import 'dom/content_guard.dart';
import 'dom/listeners.dart';
import 'fetch_transport.dart';
import 'player/player_frame.dart';
import 'ui/access_button.dart';
import 'ui/dom.dart';
import 'ui/styles.g.dart';
import 'ui/widget_view.dart';

/// Fase do ciclo de vida de um [VLibras].
enum VLibrasLifecycle { created, initialized, disposed }

/// Widget VLibras para páginas web.
///
/// ```dart
/// final vlibras = VLibras(config: VLibrasConfig(
///   exclusion: VLibrasExclusion(selectors: ['.cpf', '#dados-sigilosos']),
/// ));
/// vlibras.init();
/// ```
///
/// Nada é montado nem baixado no construtor. [init] coloca o botão de
/// acesso; [open] monta o painel e carrega o player sob demanda; [dispose]
/// remove do documento todo nó, listener, estilo e iframe criados.
class VLibras {
  /// Configuração usada (imutável).
  final VLibrasConfig config;

  final HttpTransport _transport;
  final ListenerRegistry _registry = ListenerRegistry();
  final VLibrasEventHub _events = VLibrasEventHub();
  final Disposables _d = Disposables();

  late final PreferenceStore _prefs;
  late final WidgetState _widget;
  late final ThemeState _theme;
  late final ConsentState _consent;
  late final Analytics _analytics;
  late final VLibrasApiClient _api;
  late final PlayerState _playerState;
  late final PlayerController _player;
  late final TranslationService _translation;
  late final ContentGuard _guard;

  VLibrasLifecycle _lifecycle = VLibrasLifecycle.created;
  AccessButton? _accessButton;
  _Mount? _mount;
  web.HTMLStyleElement? _documentStyle;
  Unsubscribe? _teardownTimer;

  /// Cria o widget. [excludeElement] é um predicado extra de exclusão:
  /// devolver `true` impede que o texto do elemento (e de seus filhos) seja
  /// lido ou enviado. [transport] e [storage] existem para testes e para
  /// quem precisa de outro cliente HTTP ou armazenamento.
  VLibras({
    VLibrasConfig? config,
    ElementPredicate? excludeElement,
    HttpTransport? transport,
    KeyValueStorage? storage,
  })  : config = config ?? VLibrasConfig(),
        _transport = transport ?? const FetchTransport() {
    final cfg = this.config;
    _prefs = PreferenceStore(cfg.persistence,
        fallbackStorage: storage ?? BrowserStorage.local());
    _widget = WidgetState(
        slot: _prefs.slot(PersistedKey.widget), position: cfg.position);
    _theme = ThemeState(_prefs);
    _consent = ConsentState(slot: _prefs.slot(PersistedKey.consent));
    _analytics = createAnalytics(
      options: cfg.analytics,
      transport: _transport,
      consent: _consent,
      context: () => AnalyticsContext(
          host: web.window.location.host, origin: web.window.location.origin),
    );
    _api = VLibrasApiClient(
        transport: _transport,
        endpoints: cfg.endpoints,
        timeout: cfg.requestTimeout);
    _playerState = PlayerState();
    _player = PlayerController(
      state: _playerState,
      config: cfg,
      send: (command) => _mount?.frame.send(command),
      slot: _prefs.slot(PersistedKey.player),
    );
    _player.onLoaded = () => _events.emit(const VLibrasPlayerLoaded());
    _translation = TranslationService(
      gate: TranslationGate(cfg.beforeTranslate),
      api: _api,
      events: _events,
      widget: _widget,
      player: _player,
    );
    _guard = ContentGuard(cfg.exclusion, predicate: excludeElement);
  }

  // ---------------------------------------------------------------- eventos

  /// Todos os eventos.
  Stream<VLibrasEvent> get events => _events.stream;
  Stream<VLibrasOpened> get onOpened => _events.onOpened;
  Stream<VLibrasClosed> get onClosed => _events.onClosed;
  Stream<VLibrasPlayerLoaded> get onPlayerLoaded => _events.onPlayerLoaded;
  Stream<VLibrasTranslationRequested> get onTranslationRequested =>
      _events.onTranslationRequested;
  Stream<VLibrasTranslationCompleted> get onTranslationCompleted =>
      _events.onTranslationCompleted;
  Stream<VLibrasTranslationBlocked> get onTranslationBlocked =>
      _events.onTranslationBlocked;
  Stream<VLibrasError> get onError => _events.onError;

  // ----------------------------------------------------------------- estado

  VLibrasLifecycle get lifecycle => _lifecycle;
  bool get isOpen => _widget.isOpen.value;
  bool get isEnabled => _widget.enabled.value;
  bool get isPlayerLoaded => _playerState.isLoaded.value;

  /// O painel está montado no documento (aberto ou fechado aguardando a
  /// desmontagem por inatividade).
  bool get isMounted => _mount != null;

  /// Recursos globais (listeners, timers, observers) ainda vivos. Zero
  /// depois de [dispose].
  int get activeListeners => _registry.activeCount;

  /// Regras de exclusão em uso (útil para conferir um elemento).
  bool isExcluded(web.Element element) => _guard.isExcluded(element);

  // ---------------------------------------------------------- ciclo de vida

  /// Instala o botão de acesso e os estilos de documento. Reabre o painel
  /// se a persistência disser que ele estava aberto.
  void init() {
    _ensureNotDisposed();
    if (_lifecycle == VLibrasLifecycle.initialized) return;
    _lifecycle = VLibrasLifecycle.initialized;

    _installDocumentStyle();
    if (config.showButton) {
      final button = AccessButton(config: config, onActivate: () => open());
      _accessButton = button..mount();
      _d.add(button.dispose);
    }
    _d.watch([_widget.isOpen, _widget.enabled], _syncAccessButton);
    _analytics.trackLoad();

    if (_prefs.shouldRestoreOpen()) open(automatic: true);
  }

  /// Abre o painel (monta e carrega o player na primeira vez).
  void open({bool automatic = false}) {
    _ensureNotDisposed();
    if (_lifecycle == VLibrasLifecycle.created) init();
    if (!_widget.enabled.value || _widget.isOpen.value) return;
    _cancelTeardown();
    final mount = _mount ??= _Mount(this);
    _widget.isOpen.value = true;
    _widget.persist();
    _playerState.isMounted.value = true;
    mount.onOpened();
    _events.emit(VLibrasOpened(automatic: automatic));
  }

  /// Fecha o painel. O player continua carregado até
  /// [VLibrasConfig.idleTeardown] passar sem reabrir.
  void close() {
    if (_lifecycle != VLibrasLifecycle.initialized || !_widget.isOpen.value) {
      return;
    }
    _widget.isOpen.value = false;
    _widget.persist();
    _mount?.onClosed();
    _scheduleTeardown();
    _accessButton?.focus();
    _events.emit(const VLibrasClosed());
  }

  void toggle() => isOpen ? close() : open();

  /// Volta a permitir abertura e traduções.
  void enable() {
    _ensureNotDisposed();
    _widget.enabled.value = true;
  }

  /// Fecha o painel, para a captura, cancela a tradução pendente e esconde
  /// o botão. Nenhum texto é enviado enquanto desabilitado.
  void disable() {
    if (_lifecycle == VLibrasLifecycle.disposed) return;
    _widget.enabled.value = false;
    _api.cancelPendingTranslation();
    close();
    _mount?.syncCapture();
  }

  /// Remove o widget por completo: painel, iframe do player, botão,
  /// estilos, listeners, timers e eventos. A instância não pode ser reusada.
  void dispose() {
    if (_lifecycle == VLibrasLifecycle.disposed) return;
    _lifecycle = VLibrasLifecycle.disposed;
    _api.cancelPendingTranslation();
    _cancelTeardown();
    _mount?.dispose();
    _mount = null;
    _d.dispose();
    _accessButton = null;
    _documentStyle?.remove();
    _documentStyle = null;
    web.document.body?.removeAttribute('data-vlibras-expanded');
    web.document.documentElement?.removeAttribute('data-vlibras-status');
    _player.dispose();
    _playerState.dispose();
    _widget.dispose();
    _ui.dispose();
    _theme.theme.dispose();
    _consent.status.dispose();
    unawaited(_events.close());
  }

  // ------------------------------------------------------------- tradução

  /// Traduz [text] e devolve a glosa, sem reproduzir. Passa pelo
  /// `beforeTranslate`; `null` se bloqueado, cancelado ou com erro.
  Future<String?> translate(String text) {
    _ensureNotDisposed();
    return _translation.translate(text, showTranslating: false);
  }

  /// Abre o painel (se preciso), traduz [text] e reproduz no avatar.
  Future<void> translateAndPlay(String text) async {
    _ensureNotDisposed();
    if (!_widget.enabled.value) {
      _events.emit(const VLibrasTranslationBlocked(
          TranslationBlockReason.disabled, TranslationSource.api));
      return;
    }
    open();
    await _waitForPlayer();
    if (_lifecycle == VLibrasLifecycle.disposed) return;
    await _translation.translateAndPlay(text);
  }

  // -------------------------------------------------------------- interno

  final UiState _ui = UiState();

  Future<void> _waitForPlayer() async {
    if (_playerState.isLoaded.value) return;
    final completer = Completer<void>();
    late final Unsubscribe off;
    off = _playerState.isLoaded.listen(() {
      if (_playerState.isLoaded.value && !completer.isCompleted) {
        completer.complete();
      }
    });
    final sub = _events.onClosed.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    try {
      await completer.future;
    } finally {
      off();
      await sub.cancel();
    }
    // A boas-vindas usa o player logo depois de carregar.
    if (_playerState.isPlayingWelcome.value) {
      _player.stop();
    }
  }

  void _ensureNotDisposed() {
    if (_lifecycle == VLibrasLifecycle.disposed) {
      throw StateError('VLibras já foi liberado com dispose().');
    }
  }

  void _syncAccessButton() {
    _accessButton?.sync(
        panelOpen: _widget.isOpen.value, visible: _widget.enabled.value);
  }

  void _scheduleTeardown() {
    _cancelTeardown();
    _teardownTimer = _registry.timer(config.idleTeardown, () {
      _teardownTimer = null;
      if (_widget.isOpen.value) return;
      _mount?.dispose();
      _mount = null;
      _playerState.reset();
      _playerState.isMounted.value = false;
    });
  }

  void _cancelTeardown() {
    _teardownTimer?.call();
    _teardownTimer = null;
  }

  void _installDocumentStyle() {
    if (_documentStyle != null) return;
    final style = web.document.createElement('style') as web.HTMLStyleElement;
    style
      ..setAttribute('data-vlibras', 'document')
      ..textContent = '$documentCss\n${_fontFaces(config)}';
    web.document.head?.append(style);
    _documentStyle = style;
  }

  static String _fontFaces(VLibrasConfig config) {
    const faces = [
      ('500', 'normal', '500'),
      ('500', 'italic', '500i'),
      ('600', 'normal', '600'),
      ('600', 'italic', '600i'),
      ('700', 'normal', '700'),
      ('700', 'italic', '700i'),
    ];
    return [
      for (final (weight, style, file) in faces)
        '@font-face{font-family:"VLibrasWidget_Font";'
            'src:url("${config.asset('fonts/rawline/rawline-$file.woff2')}") '
            'format("woff2");font-weight:$weight;font-style:$style;'
            'font-display:swap}',
    ].join('\n');
  }
}

/// Tudo o que existe enquanto o painel está montado: host com shadow DOM,
/// vista, iframe do player e captura de texto.
class _Mount {
  final VLibras owner;
  final Disposables d = Disposables();
  late final web.HTMLElement host;
  late final AppContext ctx;
  late final PlayerFrame frame;
  late final WidgetView view;
  late final CaptureTooltip captureTooltip;
  late final TextCapture capture;

  _Mount(this.owner) {
    final cfg = owner.config;
    host = h('div', id: widgetRootId);
    final shadow = host.attachShadow(web.ShadowRootInit(mode: 'open'));
    final style = web.document.createElement('style') as web.HTMLStyleElement
      ..textContent = widgetCss;
    shadow.append(style);

    ctx = AppContext(
      config: cfg,
      prefs: owner._prefs,
      widget: owner._widget,
      playerState: owner._playerState,
      player: owner._player,
      theme: owner._theme,
      ui: owner._ui,
      consent: owner._consent,
      analytics: owner._analytics,
      api: owner._api,
      translation: owner._translation,
      events: owner._events,
      registry: owner._registry,
    )..shadowRoot = shadow;
    d.add(ctx.dispose);

    frame = PlayerFrame(
      config: cfg,
      controller: owner._player,
      registry: owner._registry,
      transport: owner._transport,
    );
    d.add(frame.dispose);
    ctx.retryPlayer = frame.retry;

    final playerSlot = h('div',
        id: 'vlibras-player',
        cls:
            'relative h-(--player-height) w-full overflow-hidden [&>iframe]:size-full',
        children: [frame.element]);

    view = WidgetView(ctx, playerSlot: playerSlot, onRequestClose: owner.close);
    d.add(view.dispose);
    captureTooltip = CaptureTooltip(ctx);
    d.add(captureTooltip.dispose);
    shadow
      ..append(view.element)
      ..append(captureTooltip.element);

    capture = TextCapture(
      guard: owner._guard,
      registry: owner._registry,
      onCapture: _onCapture,
      onExcluded: (_) => owner._events.emit(const VLibrasTranslationBlocked(
          TranslationBlockReason.excludedElement,
          TranslationSource.textCapture)),
      onInteractive: captureTooltip.show,
      onClickAnywhere: captureTooltip.hide,
    );
    d.add(capture.dispose);
    ctx.replayClick = capture.replayClick;

    web.document.body?.append(host);
    d.add(() => host.remove());
    _syncs();
    frame.load();
  }

  void _syncs() {
    final w = owner._widget;
    final p = owner._playerState;
    final registry = owner._registry;

    // Tela estreita (`use-mobile`): só vale com o painel não expandido.
    final mq = web.window.matchMedia('(max-width: 640px)');
    var narrow = mq.matches;
    void syncMobile() => ctx.isMobile.value = narrow && !w.isExpanded.value;
    d.add(registry.mediaQuery('(max-width: 640px)', (m) {
      narrow = m;
      syncMobile();
    }));
    d.watch([w.isExpanded], syncMobile);

    // Atributos da raiz (`use-root-sync`).
    d.watch([p.status],
        () => host.setAttribute('data-status', p.status.value.name));
    d.watch([w.isOpen],
        () => host.setAttribute('data-active', '${w.isOpen.value}'));
    d.watch([w.isExpanded, w.isOpen], () {
      if (!w.isOpen.value) return;
      final body = web.document.body;
      if (w.isExpanded.value) {
        host.setAttribute('data-expanded', 'true');
        body?.setAttribute('data-vlibras-expanded', 'true');
      } else {
        host.removeAttribute('data-expanded');
        body?.removeAttribute('data-vlibras-expanded');
      }
    });
    d.add(() => web.document.body?.removeAttribute('data-vlibras-expanded'));
    d.watch([w.isTranslating], () {
      final html = web.document.documentElement;
      if (w.isTranslating.value) {
        html?.setAttribute('data-vlibras-status', 'translating');
      } else {
        html?.removeAttribute('data-vlibras-status');
      }
    });
    d.add(() =>
        web.document.documentElement?.removeAttribute('data-vlibras-status'));

    // Tema e cores da legenda (`use-subtitle-sync`).
    d.watch([owner._theme.theme], () {
      toggleClass(host, 'dark', owner._theme.isDark);
    });
    d.watch([owner._theme.theme, p.isLoaded], () {
      if (!p.isLoaded.value) return;
      if (owner._theme.isDark) {
        owner._player
            .setSubtitleColor('white', outline: 'white', shadow: 'black');
      } else {
        owner._player
            .setSubtitleColor('black', outline: 'black', shadow: 'black');
      }
    });

    // Captura de texto (`use-text-capture-sync`).
    d.watch([w.isOpen, w.enabled, p.isLoaded], syncCapture);

    // Aba oculta pausa; ao voltar retoma (`use-tab-visibility-sync`).
    d.add(registry.on<web.Event>(web.document, 'visibilitychange', (_) {
      if (!p.isLoaded.value) return;
      if (ctx.ui.dialogDepth.value > 0) return;
      final visible = web.document.visibilityState == 'visible';
      if (!visible && p.status.value != PlayerStatus.playing) return;
      if (visible && w.isPausedByUser.value != true) {
        registry.timer(const Duration(seconds: 1), owner._player.play);
      } else {
        owner._player.pause();
      }
    }));

    // Laço principal do Unity parado com o painel fechado (economia de CPU).
    d.watch([w.isOpen, p.isLoaded], () {
      if (p.isLoaded.value) frame.setMainLoopRunning(w.isOpen.value);
    });
  }

  /// Liga a captura só com painel aberto, player carregado e widget
  /// habilitado.
  void syncCapture() {
    final w = owner._widget;
    final run = owner.config.textCapture &&
        w.isOpen.value &&
        w.enabled.value &&
        owner._playerState.isLoaded.value;
    if (run) {
      capture.start();
    } else {
      capture.stop();
      captureTooltip.hide();
    }
  }

  void _onCapture(CapturedText captured) {
    captureTooltip.hide();
    ctx.ui.callback.value = null;
    if (captured.isGloss) {
      unawaited(owner._translation.playGloss(captured.text));
    } else {
      unawaited(owner._translation.translateAndPlay(captured.text,
          source: TranslationSource.textCapture));
    }
  }

  void onOpened() {
    view.panel.focus(web.FocusOptions(preventScroll: true));
  }

  void onClosed() {
    ctx.ui.closeDropdown();
    captureTooltip.hide();
  }

  void dispose() => d.dispose();
}
