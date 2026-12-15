// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'config.dart';

/// Visão mínima de um elemento, para decidir exclusão sem depender do DOM.
///
/// A camada web adapta `Element`; os testes de VM usam uma implementação
/// falsa.
abstract interface class ExclusionTarget {
  /// Nome da tag em minúsculas.
  String get tagName;
  String get id;
  bool hasClass(String className);

  /// `Element.matches`. Seletor inválido deve devolver `false`, nunca lançar.
  bool matchesSelector(String selector);

  /// Elemento pai (atravessa a fronteira do shadow DOM pelo `host`).
  ExclusionTarget? get parent;
}

/// Decide se um elemento pode ter seu texto enviado.
///
/// Port de `isValidElement` (`src/core/dom/index.ts`), com duas diferenças
/// deliberadas: as regras valem também para os **ancestrais** (no original
/// só a própria classe do elemento clicado era conferida, e a captura de
/// texto nem chamava essa função) e há seletores e predicado configuráveis.
class ExclusionRules<T extends ExclusionTarget> {
  final VLibrasExclusion options;

  /// Ids dos nós do próprio widget, que nunca são traduzidos.
  final Set<String> widgetIds;

  /// Predicado da aplicação, chamado para o elemento e cada ancestral.
  final bool Function(T target)? predicate;

  ExclusionRules(
    this.options, {
    this.widgetIds = const {},
    this.predicate,
  });

  /// `true` se [target] **ou algum ancestral** estiver excluído.
  ///
  /// Uma exceção lançada pelo predicado conta como exclusão: na dúvida, o
  /// texto não sai.
  bool isExcluded(T target) {
    ExclusionTarget? current = target;
    while (current != null) {
      if (matchesSelf(current as T)) return true;
      current = current.parent;
    }
    return false;
  }

  /// Confere só o próprio elemento (usado ao descer na árvore, quando os
  /// ancestrais já foram conferidos).
  bool matchesSelf(T target) {
    if (widgetIds.contains(target.id)) return true;
    for (final c in options.allClasses) {
      if (target.hasClass(c)) return true;
    }
    for (final s in options.selectors) {
      if (target.matchesSelector(s)) return true;
    }
    final p = predicate;
    if (p != null) {
      try {
        if (p(target)) return true;
      } catch (_) {
        return true;
      }
    }
    return false;
  }

  /// Tag cujo conteúdo não vira texto (script, style, textarea ...).
  bool isIgnoredTag(String tagName) =>
      options.ignoredTags.contains(tagName.toLowerCase());
}
