// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../core/config.dart';
import '../../core/exclusion.dart';

/// Predicado de exclusão da aplicação.
typedef ElementPredicate = bool Function(web.Element element);

/// Ids dos nós que o widget insere no documento.
const widgetRootId = 'vlibras-app-root';
const accessWrapperId = 'vlibras-access-wrapper';

/// Adapta um `Element` do DOM a [ExclusionTarget].
final class ElementTarget implements ExclusionTarget {
  final web.Element element;
  const ElementTarget(this.element);

  @override
  String get tagName => element.tagName.toLowerCase();

  @override
  String get id => element.id;

  @override
  bool hasClass(String className) => element.classList.contains(className);

  @override
  bool matchesSelector(String selector) {
    try {
      return element.matches(selector);
    } catch (_) {
      // Seletor inválido na configuração não pode derrubar a captura.
      return false;
    }
  }

  @override
  ElementTarget? get parent {
    final p = element.parentElement;
    if (p != null) return ElementTarget(p);
    final root = element.getRootNode();
    if (root.isA<web.ShadowRoot>()) {
      return ElementTarget((root as web.ShadowRoot).host);
    }
    return null;
  }
}

/// Única fonte de texto da página para o widget.
///
/// Toda leitura de conteúdo do documento passa por aqui: elementos
/// excluídos (classe `vlibras-ignore`, seletores, classes, predicado) e
/// seus descendentes nunca entram no texto devolvido.
class ContentGuard {
  final ExclusionRules<ElementTarget> rules;

  ContentGuard(VLibrasExclusion options, {ElementPredicate? predicate})
      : rules = ExclusionRules<ElementTarget>(
          options,
          widgetIds: const {widgetRootId, accessWrapperId},
          predicate: predicate == null ? null : (t) => predicate(t.element),
        );

  /// O elemento, ou algum ancestral, está excluído.
  bool isExcluded(web.Element element) =>
      rules.isExcluded(ElementTarget(element));

  /// Port de `getTextContent` (`text-capture/utils.ts`), respeitando as
  /// exclusões dentro do elemento. Devolve `null` se o próprio elemento
  /// (ou um ancestral) estiver excluído.
  String? textOf(web.Element element) {
    if (isExcluded(element)) return null;
    final gloss = element.getAttribute('data-vlibras-gloss');
    if (gloss != null && gloss.trim().isNotEmpty) return gloss;

    final tag = element.tagName.toUpperCase();
    if (tag == 'IMG') return (element as web.HTMLImageElement).alt;
    if (tag == 'INPUT') {
      final input = element as web.HTMLInputElement;
      return _isButtonInput(input) ? input.value : null;
    }
    if (tag == 'SELECT') return _selectedText(element as web.HTMLSelectElement);
    if (rules.isIgnoredTag(element.tagName)) return null;

    final buffer = StringBuffer();
    _collect(element, buffer);
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Texto de uma seleção, sem os trechos que caem em elementos excluídos.
  String textOfRange(web.Range range) {
    final rootNode = range.commonAncestorContainer;
    final parts = <String>[];

    void take(web.Text node) {
      if (!_textNodeAllowed(node)) return;
      if (!range.intersectsNode(node)) return;
      final data = node.data;
      var start = 0;
      var end = data.length;
      if (_same(node, range.startContainer)) start = range.startOffset;
      if (_same(node, range.endContainer)) end = range.endOffset;
      if (start < end) parts.add(data.substring(start, end));
    }

    if (rootNode.nodeType == web.Node.TEXT_NODE) {
      take(rootNode as web.Text);
    } else {
      final walker = web.document
          .createTreeWalker(rootNode, 0x4 /* NodeFilter.SHOW_TEXT */);
      for (var n = walker.nextNode(); n != null; n = walker.nextNode()) {
        take(n as web.Text);
      }
    }
    return parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  bool _textNodeAllowed(web.Text node) {
    final parent = node.parentElement;
    if (parent == null) return false;
    if (isExcluded(parent)) return false;
    web.Element? current = parent;
    while (current != null) {
      final tag = current.tagName.toLowerCase();
      if (tag == 'body' || tag == 'html') break;
      if (rules.isIgnoredTag(tag)) return false;
      if (current.isA<web.HTMLInputElement>()) return false;
      current = current.parentElement;
    }
    return true;
  }

  void _collect(web.Node node, StringBuffer out) {
    final children = node.childNodes;
    for (var i = 0; i < children.length; i++) {
      final child = children.item(i)!;
      final type = child.nodeType;
      if (type == web.Node.TEXT_NODE) {
        out.write((child as web.Text).data);
        continue;
      }
      if (type != web.Node.ELEMENT_NODE) continue;
      final el = child as web.Element;
      final target = ElementTarget(el);
      if (rules.matchesSelf(target)) continue;
      final tag = el.tagName.toUpperCase();
      if (rules.isIgnoredTag(tag)) continue;
      if (rules.options.skipHidden && _isHidden(el)) continue;
      if (tag == 'BR') {
        out.write('\n');
        continue;
      }
      if (tag == 'INPUT') {
        final input = el as web.HTMLInputElement;
        if (_isButtonInput(input)) out.write(' ${input.value} ');
        continue;
      }
      if (tag == 'SELECT') {
        out.write(' ${_selectedText(el as web.HTMLSelectElement)} ');
        continue;
      }
      final block = _isBlock(el);
      if (block) out.write(' ');
      _collect(el, out);
      if (block) out.write(' ');
    }
  }

  static bool _isButtonInput(web.HTMLInputElement input) {
    final type = input.type.toLowerCase();
    return type == 'submit' || type == 'button' || type == 'reset';
  }

  static String _selectedText(web.HTMLSelectElement select) {
    final options = select.selectedOptions;
    if (options.length == 0) return '';
    return (options.item(0)! as web.HTMLElement).innerText.trim();
  }

  static bool _isHidden(web.Element el) {
    if (el.hasAttribute('hidden')) return true;
    final style = web.window.getComputedStyle(el);
    return style.display == 'none' || style.visibility == 'hidden';
  }

  static bool _isBlock(web.Element el) {
    final display = web.window.getComputedStyle(el).display;
    return !display.startsWith('inline') && display != 'contents';
  }

  static bool _same(web.Node a, web.Node b) => a.strictEquals(b).toDart;
}
