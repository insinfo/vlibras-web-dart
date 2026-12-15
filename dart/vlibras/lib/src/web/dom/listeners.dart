// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../core/reactive.dart';

/// Registro de todos os listeners, timers e observers criados pelo widget.
///
/// Existe para que `dispose` consiga remover tudo e para que os testes
/// confiram que nada ficou para trás (o DOM não permite listar listeners).
class ListenerRegistry {
  int _active = 0;

  /// Recursos ainda vivos.
  int get activeCount => _active;

  /// Total global de recursos vivos de todas as instâncias (para testes).
  static int globalActiveCount = 0;

  Unsubscribe _track(void Function() release) {
    _active++;
    globalActiveCount++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      _active--;
      globalActiveCount--;
      release();
    };
  }

  /// `addEventListener` com remoção garantida.
  Unsubscribe on<T extends web.Event>(
    web.EventTarget target,
    String type,
    void Function(T event) handler, {
    bool capture = false,
    bool passive = false,
  }) {
    final jsHandler = ((web.Event e) => handler(e as T)).toJS;
    final options =
        web.AddEventListenerOptions(capture: capture, passive: passive);
    target.addEventListener(type, jsHandler, options);
    return _track(() => target.removeEventListener(
        type, jsHandler, web.EventListenerOptions(capture: capture)));
  }

  Unsubscribe timer(Duration duration, void Function() callback) {
    late Unsubscribe release;
    final t = Timer(duration, () {
      release();
      callback();
    });
    release = _track(t.cancel);
    return release;
  }

  Unsubscribe periodic(Duration duration, void Function() callback) {
    final t = Timer.periodic(duration, (_) => callback());
    return _track(t.cancel);
  }

  /// `requestAnimationFrame` com fallback por timer: em abas ocultas o
  /// quadro nunca chega (mesmo motivo do `scheduleFrame` original).
  Unsubscribe frame(void Function() callback) {
    var done = false;
    late Unsubscribe releaseTimer;
    late Unsubscribe releaseFrame;
    void run() {
      if (done) return;
      done = true;
      releaseTimer();
      releaseFrame();
      callback();
    }

    final id = web.window.requestAnimationFrame(((num _) => run()).toJS);
    releaseFrame = _track(() => web.window.cancelAnimationFrame(id));
    releaseTimer = timer(const Duration(milliseconds: 50), run);
    return () {
      done = true;
      releaseTimer();
      releaseFrame();
    };
  }

  Unsubscribe mutationObserver(
    web.Node target,
    void Function() callback,
    web.MutationObserverInit options,
  ) {
    final observer = web.MutationObserver(
        ((JSArray<web.MutationRecord> _, web.MutationObserver __) => callback())
            .toJS);
    observer.observe(target, options);
    return _track(() => observer.disconnect());
  }

  Unsubscribe intersectionObserver(
    web.Element target,
    void Function(bool isIntersecting) callback,
  ) {
    final observer = web.IntersectionObserver(
        ((JSArray<web.IntersectionObserverEntry> entries,
            web.IntersectionObserver _) {
          if (entries.length > 0) callback(entries.toDart.first.isIntersecting);
        }).toJS,
        web.IntersectionObserverInit(threshold: 0.1.toJS));
    observer.observe(target);
    return _track(() => observer.disconnect());
  }

  Unsubscribe mediaQuery(String query, void Function(bool matches) callback) {
    final mql = web.window.matchMedia(query);
    return on<web.MediaQueryListEvent>(
        mql, 'change', (e) => callback(e.matches));
  }
}
