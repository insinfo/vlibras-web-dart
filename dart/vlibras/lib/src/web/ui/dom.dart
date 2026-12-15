// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Cria um elemento HTML com classes, atributos, estilo e filhos.
web.HTMLElement h(
  String tag, {
  String? cls,
  String? id,
  Map<String, String>? attrs,
  Map<String, String>? style,
  String? text,
  List<web.Node?> children = const [],
}) {
  final el = web.document.createElement(tag) as web.HTMLElement;
  if (id != null) el.id = id;
  if (cls != null && cls.trim().isNotEmpty) el.className = cls.trim();
  attrs?.forEach((k, v) => el.setAttribute(k, v));
  style?.forEach((k, v) => el.style.setProperty(k, v));
  if (text != null) el.textContent = text;
  for (final c in children) {
    if (c != null) el.append(c);
  }
  return el;
}

/// Nó de texto.
web.Text txt(String value) => web.document.createTextNode(value);

/// Elemento SVG simples (só o spinner usa).
web.Element svg(String markup) {
  final holder = web.document.createElement('div');
  holder.innerHTML = markup.toJS;
  return holder.firstElementChild!;
}

/// Troca todos os filhos de [parent].
void setChildren(web.Element parent, List<web.Node?> children) {
  while (parent.firstChild != null) {
    parent.removeChild(parent.firstChild!);
  }
  for (final c in children) {
    if (c != null) parent.append(c);
  }
}

/// Liga/desliga uma classe.
void toggleClass(web.Element el, String cls, bool on) {
  for (final c in cls.split(' ').where((c) => c.isNotEmpty)) {
    if (on) {
      el.classList.add(c);
    } else {
      el.classList.remove(c);
    }
  }
}

/// Define ou remove um atributo.
void setAttr(web.Element el, String name, String? value) {
  if (value == null) {
    el.removeAttribute(name);
  } else {
    el.setAttribute(name, value);
  }
}

/// Liga/desliga `inert` (propriedade nativa; o atributo serve de reserva
/// em navegadores sem suporte).
void setInert(web.HTMLElement el, bool inert) {
  el.inert = inert;
  setAttr(el, 'inert', inert ? '' : null);
}

/// Junta classes ignorando nulos/falsos e resolvendo conflitos simples de
/// utilitários Tailwind: vale a última ocorrência do mesmo grupo (versão
/// mínima do `tailwind-merge` usado pelo `cn` original).
String cn(List<Object?> parts) {
  final tokens = <String>[];
  for (final p in parts) {
    if (p is String) tokens.addAll(p.split(RegExp(r'\s+')));
  }
  final result = <String>[];
  final groupIndex = <String, int>{};
  for (final t in tokens) {
    if (t.isEmpty) continue;
    final key = _conflictKey(t);
    if (key != null && groupIndex.containsKey(key)) {
      result[groupIndex[key]!] = '';
    }
    if (key != null) groupIndex[key] = result.length;
    result.add(t);
  }
  return result.where((t) => t.isNotEmpty).join(' ');
}

const _textSizes = {
  'xs', 'sm', 'base', 'lg', 'xl', '2xl', '3xl', '4xl', //
};

/// Grupo de conflito de uma classe, ou `null` se não houver.
String? _conflictKey(String token) {
  final lastColon = token.lastIndexOf(':');
  final variant = lastColon >= 0 ? token.substring(0, lastColon + 1) : '';
  var util = lastColon >= 0 ? token.substring(lastColon + 1) : token;
  final important = util.endsWith('!') || util.startsWith('!');
  util = util.replaceAll('!', '');
  final neg = util.startsWith('-');
  if (neg) util = util.substring(1);

  String? group;
  const prefixes = [
    'min-w-', 'max-w-', 'min-h-', 'max-h-', 'size-', 'w-', 'h-', //
    'px-', 'py-', 'pt-', 'pb-', 'pl-', 'pr-', 'p-',
    'mx-', 'my-', 'mt-', 'mb-', 'ml-', 'mr-', 'm-',
    'gap-x-', 'gap-y-', 'gap-', 'rounded-', 'bg-', 'inset-x-', 'inset-y-',
    'inset-', 'top-', 'bottom-', 'left-', 'right-', 'z-', 'opacity-',
  ];
  for (final p in prefixes) {
    if (util.startsWith(p)) {
      group = p;
      break;
    }
  }
  if (util == 'rounded') group = 'rounded-';
  if (util.startsWith('text-')) {
    final v = util.substring(5);
    group = _textSizes.contains(v) || v.startsWith('[')
        ? 'text-size'
        : 'text-color';
  }
  if (util == 'hidden' ||
      util == 'flex' ||
      util == 'grid' ||
      util == 'block' ||
      util == 'inline-block' ||
      util == 'inline' ||
      util == 'contents' ||
      util == 'inline-flex') {
    group = 'display';
  }
  if (group == null) return null;
  return '$variant$group${important ? '!' : ''}';
}
