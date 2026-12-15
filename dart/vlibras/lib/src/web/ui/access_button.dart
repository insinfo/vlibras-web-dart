// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../core/config.dart';
import '../dom/content_guard.dart';

/// Botão flutuante de acesso, em shadow DOM (port de `src/loader/index.js`).
class AccessButton {
  final VLibrasConfig config;
  final void Function() onActivate;

  late final web.HTMLDivElement host;
  late final web.HTMLButtonElement button;
  late final web.HTMLElement access;

  AccessButton({required this.config, required this.onActivate}) {
    final side = config.position == VLibrasPosition.left ? 'left' : 'right';
    host = web.HTMLDivElement()..id = accessWrapperId;
    final shadow = host.attachShadow(web.ShadowRootInit(mode: 'open'));
    final popup = config.asset('images/vlibras-popup.webp');
    final icon = config.asset('images/vlibras-access.svg');
    shadow.innerHTML = '''
<div id="vlibras-access">
  <img id="vlibras-popup" src="$popup" alt="" aria-hidden="true" />
  <button type="button" aria-label="Conteúdo acessível em Libras usando o VLibras Widget com opções dos Avatares Ícaro, Hosana ou Guga." aria-expanded="false" id="vlibras-button">
    <img src="$icon" alt="" aria-hidden="true" />
  </button>
</div>
<style>
  #vlibras-access {
    display: flex;
    align-items: center;
    position: fixed;
    z-index: 2147483639;
    $side: 10px;
    flex-direction: ${side == 'left' ? 'row-reverse' : 'row'};
    top: calc(50vh - 20px);
    transition: all .5s ease;
    width: 40px;
    height: 40px;
  }
  #vlibras-access:hover,
  #vlibras-access:has(#vlibras-button:focus-visible) {
    width: 200px;
  }
  #vlibras-button,
  #vlibras-popup {
    border-radius: 8px;
    overflow: hidden;
    height: 40px;
  }
  #vlibras-button {
    $side: 0;
    z-index: 1;
    position: absolute;
    width: 40px;
    border: none;
    padding: 0;
    cursor: pointer;
    outline: var(--vlibras-btn-outline);
  }
  #vlibras-button:focus-visible {
    outline: var(--vlibras-btn-focus-visible-outline, 2px solid #fff);
    box-shadow: var(--vlibras-btn-focus-visible-shadow, 0 0 10px 4px #1351b4);
  }
  #vlibras-button:hover {
    filter: var(--vlibras-btn-hover-filter, brightness(1.1));
  }
  @media (prefers-reduced-motion: reduce) {
    #vlibras-access { transition: none; }
  }
</style>'''
        .toJS;
    button = shadow.querySelector('#vlibras-button')! as web.HTMLButtonElement;
    access = shadow.querySelector('#vlibras-access')! as web.HTMLElement;
    button.addEventListener('click', ((web.Event _) => onActivate()).toJS);
  }

  void mount() => web.document.body?.append(host);

  /// Mostra o botão só com o painel fechado (`use-access-wrapper-sync`).
  void sync({required bool panelOpen, required bool visible}) {
    access.style.display = (panelOpen || !visible) ? 'none' : 'flex';
    button.setAttribute('aria-expanded', '$panelOpen');
  }

  void focus() => button.focus(web.FocusOptions(preventScroll: true));

  void dispose() => host.remove();
}
