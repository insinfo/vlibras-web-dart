// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:convert';

/// Nó da árvore de prefixos de sinais (`src/common/lib/trie.ts`).
class SignTrieNode {
  final Map<String, SignTrieNode> children;
  final bool end;
  const SignTrieNode(this.children, this.end);

  factory SignTrieNode.fromJson(Object? json) {
    if (json is! Map) return const SignTrieNode({}, false);
    final rawChildren = json['children'];
    final children = <String, SignTrieNode>{};
    if (rawChildren is Map) {
      rawChildren.forEach((k, v) => children['$k'] = SignTrieNode.fromJson(v));
    }
    return SignTrieNode(children, json['end'] == true);
  }
}

/// Árvore de prefixos com todos os sinais do dicionário.
class SignTrie {
  final SignTrieNode root;
  const SignTrie(this.root);

  factory SignTrie.fromJson(Map<String, Object?> json) =>
      SignTrie(SignTrieNode.fromJson(json['root']));

  /// Aceita o JSON como texto; em caso de erro devolve uma árvore vazia.
  factory SignTrie.parse(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map) return SignTrie.fromJson(decoded.cast());
    } catch (_) {}
    return const SignTrie(SignTrieNode({}, false));
  }

  /// Chama [onMatch] para cada sinal que começa com [prefix].
  void loadSigns(String prefix, void Function(String word) onMatch) {
    final keyWord = prefix.toUpperCase();
    SignTrieNode? node = root;
    for (final rune in keyWord.runes) {
      node = node!.children[String.fromCharCode(rune)];
      if (node == null) return;
    }
    // A profundidade da recursão é o tamanho da palavra, não o número de
    // sinais; a ordem de visita é a mesma do original.
    void visit(SignTrieNode n, String word) {
      if (n.end) onMatch(word);
      n.children.forEach((c, child) => visit(child, word + c));
    }

    visit(node!, keyWord);
  }

  /// Lista os sinais que começam com [prefix] (todos, se vazio).
  List<String> searchSigns([String prefix = '']) {
    final result = <String>[];
    loadSigns(prefix, result.add);
    return result;
  }
}
