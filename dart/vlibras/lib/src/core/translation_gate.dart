// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

import 'config.dart';
import 'events.dart';

/// Resultado da passagem de um texto pelo portão.
sealed class GateDecision {
  const GateDecision();
}

/// O texto pode ser enviado (eventualmente alterado pelo gancho).
final class GateAllow extends GateDecision {
  final String text;
  const GateAllow(this.text);
}

final class GateBlock extends GateDecision {
  final TranslationBlockReason reason;
  final Object? error;
  const GateBlock(this.reason, [this.error]);
}

/// Normalização e gancho `beforeTranslate`, aplicados a todo texto antes
/// de qualquer requisição.
class TranslationGate {
  final BeforeTranslate? hook;
  const TranslationGate(this.hook);

  /// Colapsa espaços e quebras de linha, como o `innerText().trim()`.
  static String normalize(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Port de `isValidTranslationText`: exige ao menos uma letra ou número.
  static bool isValidTranslationText(String text) {
    if (text.trim().isEmpty) return false;
    return RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(text);
  }

  Future<GateDecision> check(String text) async {
    final normalized = normalize(text);
    if (!isValidTranslationText(normalized)) {
      return const GateBlock(TranslationBlockReason.invalidText);
    }
    final h = hook;
    if (h == null) return GateAllow(normalized);

    String? result;
    try {
      result = await h(normalized);
    } catch (e) {
      // Gancho com defeito não pode deixar o texto passar.
      return GateBlock(TranslationBlockReason.cancelledByHook, e);
    }
    if (result == null) {
      return const GateBlock(TranslationBlockReason.cancelledByHook);
    }
    final altered = normalize(result);
    if (altered.isEmpty) {
      return const GateBlock(TranslationBlockReason.cancelledByHook);
    }
    if (!isValidTranslationText(altered)) {
      return const GateBlock(TranslationBlockReason.invalidText);
    }
    return GateAllow(altered);
  }
}
