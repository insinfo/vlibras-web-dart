// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'package:web/web.dart' as web;

import '../core/persistence.dart';

/// Adapta `localStorage`/`sessionStorage` a [KeyValueStorage].
///
/// Toda operação é protegida: em modo privado ou com o armazenamento
/// bloqueado por política do navegador, o acesso lança exceção.
class BrowserStorage implements KeyValueStorage {
  final web.Storage? Function() _resolve;

  BrowserStorage.local() : _resolve = _local;
  BrowserStorage.session() : _resolve = _session;

  static web.Storage? _local() {
    try {
      return web.window.localStorage;
    } catch (_) {
      return null;
    }
  }

  static web.Storage? _session() {
    try {
      return web.window.sessionStorage;
    } catch (_) {
      return null;
    }
  }

  @override
  String? read(String key) {
    try {
      return _resolve()?.getItem(key);
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String key, String value) {
    try {
      _resolve()?.setItem(key, value);
    } catch (_) {}
  }

  @override
  void remove(String key) {
    try {
      _resolve()?.removeItem(key);
    } catch (_) {}
  }
}
