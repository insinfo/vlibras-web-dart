// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

import 'api_client.dart';
import 'errors.dart';
import 'events.dart';
import 'player/player_controller.dart';
import 'translation_gate.dart';
import 'widget_state.dart';

/// Resultado interno de uma passagem completa.
typedef _Outcome = ({String? gloss, String? allowedText, bool superseded});

/// Único caminho por onde um texto chega ao tradutor.
///
/// Junta o portão (normalização + `beforeTranslate`), o cliente HTTP, os
/// eventos e o player (port de `use-translate.ts`, `use-text-capture-sync.ts`
/// e `use-window-sync.ts`). A verificação de exclusão de elementos acontece
/// antes, na camada web, porque depende do DOM: aqui chega só texto de
/// elemento autorizado.
class TranslationService {
  final TranslationGate gate;
  final VLibrasApiClient api;
  final VLibrasEventHub events;
  final WidgetState widget;
  final PlayerController player;

  TranslationService({
    required this.gate,
    required this.api,
    required this.events,
    required this.widget,
    required this.player,
  });

  /// Traduz e devolve a glosa, sem reproduzir. `null` se bloqueado,
  /// substituído por um pedido mais novo ou com erro.
  Future<String?> translate(
    String text, {
    TranslationSource source = TranslationSource.api,
    bool showTranslating = true,
  }) async {
    final outcome = await _run(text, source, showTranslating, stopFirst: false);
    return outcome.gloss;
  }

  /// Traduz e reproduz. Se o tradutor falhar, reproduz o próprio texto
  /// autorizado (o player soletra), como o `play(gloss || text)` original.
  Future<void> translateAndPlay(
    String text, {
    TranslationSource source = TranslationSource.api,
    bool showTranslating = true,
  }) async {
    final outcome = await _run(text, source, showTranslating, stopFirst: true);
    final allowed = outcome.allowedText;
    if (outcome.superseded || allowed == null) return;
    if (!widget.enabled.value) return;
    player.play(outcome.gloss ?? allowed);
  }

  /// Reproduz uma glosa pronta (atributo `data-vlibras-gloss`) sem passar
  /// pelo tradutor, mas ainda pelo `beforeTranslate`: o player baixa os
  /// sinais palavra a palavra do servidor do dicionário.
  Future<void> playGloss(String gloss,
      {TranslationSource source = TranslationSource.textCapture}) async {
    final allowed = await _authorize(gloss, source);
    if (allowed == null) return;
    player.stop();
    player.state.isGlossTranslated.value = false;
    player.play(allowed);
  }

  /// Aplica estado habilitado e portão. Devolve o texto autorizado.
  Future<String?> _authorize(String text, TranslationSource source) async {
    if (!widget.enabled.value) {
      events.emit(
          VLibrasTranslationBlocked(TranslationBlockReason.disabled, source));
      return null;
    }
    final decision = await gate.check(text);
    switch (decision) {
      case GateBlock(:final reason, :final error):
        events.emit(VLibrasTranslationBlocked(reason, source));
        if (error != null) {
          events.emit(VLibrasError(VLibrasErrorCode.hookError, error));
        }
        return null;
      case GateAllow(text: final allowed):
        // O widget pode ter sido desabilitado enquanto o gancho rodava.
        if (!widget.enabled.value) {
          events.emit(VLibrasTranslationBlocked(
              TranslationBlockReason.disabled, source));
          return null;
        }
        return allowed;
    }
  }

  Future<_Outcome> _run(
      String text, TranslationSource source, bool showTranslating,
      {required bool stopFirst}) async {
    final allowed = await _authorize(text, source);
    if (allowed == null) {
      return (gloss: null, allowedText: null, superseded: false);
    }
    if (stopFirst) player.stop();

    widget.text.value = allowed;
    widget.isTranslating.value = showTranslating;
    events.emit(VLibrasTranslationRequested(allowed, source));

    final result = await api.translate(allowed);

    switch (result) {
      case TranslationSuperseded():
        return (gloss: null, allowedText: allowed, superseded: true);
      case TranslationSuccess(:final gloss):
        events.emit(VLibrasTranslationCompleted(allowed, gloss, source));
        _settle(gloss);
        return (gloss: gloss, allowedText: allowed, superseded: false);
      case TranslationFailure(:final code, :final cause):
        events.emit(VLibrasError(code, cause));
        _settle(null);
        return (gloss: null, allowedText: allowed, superseded: false);
    }
  }

  void _settle(String? gloss) {
    player.state.gloss.value = gloss;
    player.state.isGlossTranslated.value = gloss != null;
    widget.isTranslating.value = false;
  }
}
