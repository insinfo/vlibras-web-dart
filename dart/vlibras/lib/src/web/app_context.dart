// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'package:web/web.dart' as web;

import '../core/analytics.dart';
import '../core/api_client.dart';
import '../core/config.dart';
import '../core/events.dart';
import '../core/persistence.dart';
import '../core/player/player_controller.dart';
import '../core/reactive.dart';
import '../core/translation_service.dart';
import '../core/widget_state.dart';
import 'dom/listeners.dart';

/// Tudo o que os componentes da UI compartilham (no lugar dos stores
/// globais do zustand: aqui cada instância do widget tem o seu).
class AppContext {
  final VLibrasConfig config;
  final PreferenceStore prefs;
  final WidgetState widget;
  final PlayerState playerState;
  final PlayerController player;
  final ThemeState theme;
  final UiState ui;
  final ConsentState consent;
  final Analytics analytics;
  final VLibrasApiClient api;
  final TranslationService translation;
  final VLibrasEventHub events;
  final ListenerRegistry registry;

  /// Tela estreita (`max-width: 640px`) e painel não expandido.
  final Signal<bool> isMobile = Signal(false);

  /// Sinal de "carregamento do dicionário" compartilhado entre aberturas.
  final dictionaryHistory = Signal<List<String>>([]);

  late final web.ShadowRoot shadowRoot;

  /// `<section id="vlibras-app-panel">`, onde diálogos e telas são montados.
  late final web.HTMLElement panel;

  /// `#vlibras-app-content`, que fica `inert` sob diálogos.
  late final web.HTMLElement content;

  /// Recarrega o player depois de falha.
  void Function() retryPlayer = () {};

  /// Botão "Interagir"/"Acessar link": repete o clique sem capturar.
  void Function(web.HTMLElement element) replayClick = (_) {};

  AppContext({
    required this.config,
    required this.prefs,
    required this.widget,
    required this.playerState,
    required this.player,
    required this.theme,
    required this.ui,
    required this.consent,
    required this.analytics,
    required this.api,
    required this.translation,
    required this.events,
    required this.registry,
  });

  String asset(String relativePath) => config.asset(relativePath).toString();

  /// Elemento com foco dentro do shadow DOM (ou do documento).
  web.Element? get activeElement =>
      shadowRoot.activeElement ?? web.document.activeElement;

  void dispose() {
    isMobile.dispose();
    dictionaryHistory.dispose();
  }
}
