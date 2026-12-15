// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

import 'errors.dart';

/// Origem de um pedido de tradução.
enum TranslationSource {
  /// Clique ou seleção de texto na página (captura de texto).
  textCapture,

  /// Caixa do Tradutor no painel.
  translator,

  /// Chamada pela API Dart (`VLibras.translate`).
  api,
}

/// Eventos emitidos pelo widget.
sealed class VLibrasEvent {
  const VLibrasEvent();
}

/// O painel foi aberto. [automatic] indica reabertura pela persistência.
final class VLibrasOpened extends VLibrasEvent {
  final bool automatic;
  const VLibrasOpened({this.automatic = false});

  @override
  String toString() => 'VLibrasOpened(automatic: $automatic)';
}

/// O painel foi fechado.
final class VLibrasClosed extends VLibrasEvent {
  const VLibrasClosed();

  @override
  String toString() => 'VLibrasClosed()';
}

/// O player Unity terminou de carregar.
final class VLibrasPlayerLoaded extends VLibrasEvent {
  const VLibrasPlayerLoaded();

  @override
  String toString() => 'VLibrasPlayerLoaded()';
}

/// Um texto passou pelas exclusões e pelo `beforeTranslate` e vai ser
/// enviado ao tradutor.
final class VLibrasTranslationRequested extends VLibrasEvent {
  final String text;
  final TranslationSource source;
  const VLibrasTranslationRequested(this.text, this.source);

  @override
  String toString() =>
      'VLibrasTranslationRequested(${source.name}, ${text.length} caracteres)';
}

/// O tradutor devolveu a glosa.
final class VLibrasTranslationCompleted extends VLibrasEvent {
  final String text;
  final String gloss;
  final TranslationSource source;
  const VLibrasTranslationCompleted(this.text, this.gloss, this.source);

  @override
  String toString() => 'VLibrasTranslationCompleted(${source.name}: $gloss)';
}

/// Um envio foi bloqueado antes de sair do navegador (elemento excluído ou
/// cancelamento pelo `beforeTranslate`). Não carrega o texto bloqueado.
final class VLibrasTranslationBlocked extends VLibrasEvent {
  final TranslationBlockReason reason;
  final TranslationSource source;
  const VLibrasTranslationBlocked(this.reason, this.source);

  @override
  String toString() =>
      'VLibrasTranslationBlocked(${reason.name}, ${source.name})';
}

/// Motivo de um bloqueio.
enum TranslationBlockReason {
  /// O elemento clicado (ou um ancestral) casa com as regras de exclusão.
  excludedElement,

  /// O `beforeTranslate` devolveu `null` ou texto vazio.
  cancelledByHook,

  /// Não havia letra nem número no texto.
  invalidText,

  /// O widget está desabilitado.
  disabled,
}

/// Falha em requisição, no player ou em um gancho da aplicação.
final class VLibrasError extends VLibrasEvent {
  final VLibrasErrorCode code;
  final Object? cause;
  const VLibrasError(this.code, [this.cause]);

  String get message => code.message;

  @override
  String toString() => 'VLibrasError(${code.name}: $message)';
}

/// Distribui os eventos em `Stream`s de transmissão.
class VLibrasEventHub {
  final StreamController<VLibrasEvent> _controller =
      StreamController<VLibrasEvent>.broadcast(sync: true);

  Stream<VLibrasEvent> get stream => _controller.stream;

  Stream<VLibrasOpened> get onOpened => stream.whereType<VLibrasOpened>();
  Stream<VLibrasClosed> get onClosed => stream.whereType<VLibrasClosed>();
  Stream<VLibrasTranslationRequested> get onTranslationRequested =>
      stream.whereType<VLibrasTranslationRequested>();
  Stream<VLibrasTranslationCompleted> get onTranslationCompleted =>
      stream.whereType<VLibrasTranslationCompleted>();
  Stream<VLibrasTranslationBlocked> get onTranslationBlocked =>
      stream.whereType<VLibrasTranslationBlocked>();
  Stream<VLibrasError> get onError => stream.whereType<VLibrasError>();
  Stream<VLibrasPlayerLoaded> get onPlayerLoaded =>
      stream.whereType<VLibrasPlayerLoaded>();

  bool get isClosed => _controller.isClosed;

  void emit(VLibrasEvent event) {
    if (_controller.isClosed) return;
    _controller.add(event);
  }

  Future<void> close() => _controller.close();
}

extension _WhereType on Stream<VLibrasEvent> {
  Stream<T> whereType<T extends VLibrasEvent>() =>
      where((e) => e is T).cast<T>();
}
