// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../core/reactive.dart';
import '../dom/content_guard.dart';
import '../dom/listeners.dart';

/// Texto capturado de um clique, já autorizado pelo [ContentGuard].
class CapturedText {
  final String text;
  final web.Element element;

  /// O texto veio de `data-vlibras-gloss` e vai direto ao player.
  final bool isGloss;
  const CapturedText(this.text, this.element, {this.isGloss = false});
}

/// Elemento interativo clicado (link ou botão), para o tooltip
/// "Acessar link" / "Interagir".
class InteractiveTarget {
  final web.HTMLElement element;
  final web.MouseEvent event;
  final bool isLink;
  const InteractiveTarget(this.element, this.event, {required this.isLink});
}

/// Captura de texto por clique na página (port de
/// `src/widget/utils/text-capture`).
///
/// Diferenças em relação ao original:
/// - elementos excluídos (e o que estiver dentro deles) não recebem as
///   classes de destaque e o clique neles segue para a página normalmente;
/// - o texto de seleções é montado só com os trechos fora de elementos
///   excluídos;
/// - o modo palavra por palavra (`isWordByWord`), que o widget original não
///   usava, não foi portado.
class TextCapture {
  final ContentGuard guard;
  final ListenerRegistry registry;
  final void Function(CapturedText captured) onCapture;
  final void Function(web.Element element) onExcluded;
  final void Function(InteractiveTarget target) onInteractive;
  final void Function() onClickAnywhere;
  final String hoverClass;
  final String activeClass;

  Disposables? _active;
  bool _dispatchingSynthetic = false;

  TextCapture({
    required this.guard,
    required this.registry,
    required this.onCapture,
    required this.onExcluded,
    required this.onInteractive,
    required this.onClickAnywhere,
    this.hoverClass = 'vlibras--hover',
    this.activeClass = 'vlibras--active',
  });

  bool get isRunning => _active != null;

  void start() {
    if (_active != null) return;
    final d = Disposables();
    final body = web.document.body;
    if (body == null) return;
    d.add(registry.on<web.MouseEvent>(body, 'mouseover', _onMouseOver));
    d.add(registry.on<web.MouseEvent>(body, 'mouseout', _onMouseOut));
    d.add(registry.on<web.MouseEvent>(body, 'click', _onClick, capture: true));
    _active = d;
  }

  void stop() {
    _active?.dispose();
    _active = null;
    _removeAll(hoverClass);
    _removeAll(activeClass);
  }

  void dispose() {
    stop();
  }

  /// Repete o clique original no elemento, sem capturar de novo (botão do
  /// tooltip).
  void replayClick(web.HTMLElement element) {
    _dispatchingSynthetic = true;
    try {
      element.dispatchEvent(web.MouseEvent(
          'click', web.MouseEventInit(bubbles: true, cancelable: true)));
    } finally {
      _dispatchingSynthetic = false;
    }
  }

  web.Element? _elementOf(web.Event event) {
    final target = event.target;
    if (target == null || !target.isA<web.Element>()) return null;
    return target as web.Element;
  }

  static bool _isWidget(web.Element el) =>
      el.closest('#$widgetRootId, #$accessWrapperId') != null;

  void _onMouseOver(web.MouseEvent event) {
    final el = _elementOf(event);
    if (el == null || _isWidget(el) || guard.isExcluded(el)) return;
    if (isValidElement(el)) el.classList.add(hoverClass);
  }

  void _onMouseOut(web.MouseEvent event) {
    _elementOf(event)?.classList.remove(hoverClass);
  }

  void _onClick(web.MouseEvent event) {
    if (_dispatchingSynthetic) return;
    final el = _elementOf(event);
    if (el == null) return;
    // Clique no próprio widget (o shadow DOM retargeta para o host): não é
    // conteúdo da página e não pode fechar o tooltip antes do botão dele.
    if (_isWidget(el)) return;

    onClickAnywhere();
    _removeAll(activeClass);

    // Clique em conteúdo excluído: o widget não toca no evento nem lê nada.
    if (guard.isExcluded(el)) {
      onExcluded(el);
      return;
    }

    final selection = web.window.getSelection();
    final hasSelection = selection != null &&
        !selection.isCollapsed &&
        selection.toString().trim().isNotEmpty;

    if (!hasSelection) el.classList.add(activeClass);
    if (!isValidElement(el)) return;

    if (hasSelection) {
      final text = _selectionText(selection);
      if (text.isNotEmpty) onCapture(CapturedText(text, el));
      return;
    }

    event.preventDefault();
    event.stopPropagation();

    final gloss = el.getAttribute('data-vlibras-gloss');
    final text = guard.textOf(el)?.trim();
    if (text != null && text.isNotEmpty) {
      onCapture(CapturedText(text, el,
          isGloss: gloss != null && gloss.trim().isNotEmpty));
    }

    final isLink = _isLink(el);
    final interactive = isLink ? el as web.HTMLElement : findInteractive(el);
    if (interactive != null) {
      onInteractive(
          InteractiveTarget(interactive, event, isLink: _isLink(interactive)));
    }
    final tag = el.tagName.toUpperCase();
    if (tag == 'LABEL') {
      _toggleChecked(el);
    } else if (_isButton(el) || _isSubmitInput(el)) {
      onInteractive(
          InteractiveTarget(el as web.HTMLElement, event, isLink: false));
    }
  }

  String _selectionText(web.Selection selection) {
    final parts = <String>[];
    for (var i = 0; i < selection.rangeCount; i++) {
      final t = guard.textOfRange(selection.getRangeAt(i));
      if (t.isNotEmpty) parts.add(t);
    }
    return parts.join(' ').trim();
  }

  /// Port de `isValidElement` da captura.
  bool isValidElement(web.Element el) {
    if (el.matches('.vlibras-links')) return false;
    return _hasOwnText(el) ||
        findInteractive(el) != null ||
        _isSubmitInput(el) ||
        _isValidImage(el) ||
        el.tagName.toUpperCase() == 'SELECT';
  }

  /// Port de `findInteractiveElement`: sobe até achar link, botão ou
  /// elemento com `onclick`, parando no `body` e nos filhos diretos dele.
  web.HTMLElement? findInteractive(web.Element el) {
    final body = web.document.body;
    web.Element? current = el;
    while (current != null) {
      if (body == null || _same(current, body)) break;
      final parent = current.parentElement;
      if (parent != null && _same(parent, body)) break;
      final tag = current.tagName.toUpperCase();
      if (tag == 'A' || tag == 'BUTTON') return current as web.HTMLElement;
      if (current.isA<web.HTMLElement>() &&
          (current as web.HTMLElement).onclick != null &&
          tag != 'SVG' &&
          tag != 'PATH') {
        return current;
      }
      current = parent;
    }
    return null;
  }

  static bool _hasOwnText(web.Element el) {
    final nodes = el.childNodes;
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes.item(i)!;
      if (n.nodeType == web.Node.TEXT_NODE &&
          (n.textContent ?? '').trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  static bool _isLink(web.Element el) =>
      el.tagName.toUpperCase() == 'A' &&
      (el as web.HTMLAnchorElement).href.isNotEmpty;

  static bool _isButton(web.Element el) =>
      el.tagName.toUpperCase() == 'BUTTON' ||
      el.getAttribute('role') == 'button';

  static bool _isSubmitInput(web.Element el) =>
      el.tagName.toUpperCase() == 'INPUT' &&
      (el as web.HTMLInputElement).type == 'submit';

  static bool _isValidImage(web.Element el) =>
      el.tagName.toUpperCase() == 'IMG' &&
      (el as web.HTMLImageElement).alt.trim().isNotEmpty;

  static void _toggleChecked(web.Element el) {
    final parent = el.parentElement;
    if (parent == null) return;
    final input = parent.querySelector('input');
    if (input == null || !input.isA<web.HTMLInputElement>()) return;
    final i = input as web.HTMLInputElement;
    if (i.type == 'radio' || i.type == 'checkbox') i.checked = !i.checked;
  }

  static void _removeAll(String className) {
    final list = web.document.querySelectorAll('.$className');
    for (var i = 0; i < list.length; i++) {
      (list.item(i)! as web.Element).classList.remove(className);
    }
  }

  static bool _same(web.Node a, web.Node b) => a.strictEquals(b).toDart;
}
