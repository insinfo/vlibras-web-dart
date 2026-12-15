// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:convert';

/// Armazenamento chave/valor de texto (o `localStorage`, por exemplo).
abstract interface class KeyValueStorage {
  String? read(String key);
  void write(String key, String value);
  void remove(String key);
}

/// Armazenamento só em memória: nada sobrevive ao recarregamento da página.
class MemoryStorage implements KeyValueStorage {
  final Map<String, String> _data = {};

  /// Cópia do conteúdo atual, útil em testes.
  Map<String, String> get snapshot => Map.unmodifiable(_data);

  @override
  String? read(String key) => _data[key];

  @override
  void write(String key, String value) => _data[key] = value;

  @override
  void remove(String key) => _data.remove(key);
}

/// Chaves lógicas persistidas pelo widget.
enum PersistedKey {
  /// `isOpen` e `opacity` do painel (`@vlibras-widget` no original).
  widget('-widget'),

  /// Velocidade, legendas, avatar e região (`@vlibras/player`).
  player('/player'),

  /// Tema claro/escuro (`@vlibras-theme`).
  theme('-theme'),

  /// Consentimento do analytics (`@vlibras-consent`).
  consent('-consent'),

  /// Sinais tocados recentemente no dicionário
  /// (`@vlibras/dictionary-history`).
  dictionaryHistory('/dictionary-history');

  final String suffix;
  const PersistedKey(this.suffix);
}

/// Como (e se) o widget guarda preferências entre visitas.
class VLibrasPersistence {
  /// `false` desliga toda leitura e escrita: o widget usa só memória.
  final bool enabled;

  /// Prefixo das chaves. Com o padrão `@vlibras` as chaves são idênticas às
  /// do original (`@vlibras-widget`, `@vlibras/player` ...), o que preserva
  /// as preferências de quem já usava o widget oficial.
  final String keyPrefix;

  /// Reabre o painel sozinho quando ele estava aberto na visita anterior
  /// (comportamento do loader original).
  final bool restoreOpenState;

  /// Armazenamento alternativo (ex.: `sessionStorage`). `null` usa o
  /// `localStorage` do navegador.
  final KeyValueStorage? storage;

  const VLibrasPersistence.localStorage({
    this.keyPrefix = '@vlibras',
    this.restoreOpenState = true,
  })  : enabled = true,
        storage = null;

  /// Usa um armazenamento fornecido pela aplicação.
  const VLibrasPersistence.custom(
    KeyValueStorage this.storage, {
    this.keyPrefix = '@vlibras',
    this.restoreOpenState = true,
  }) : enabled = true;

  /// Não lê nem grava nada; o widget nunca reabre sozinho.
  const VLibrasPersistence.none()
      : enabled = false,
        keyPrefix = '@vlibras',
        restoreOpenState = false,
        storage = null;

  /// Nome físico da chave.
  String keyFor(PersistedKey key) => '$keyPrefix${key.suffix}';
}

/// Lê e grava um objeto no formato do middleware `persist` do zustand
/// (`{"state": {...}, "version": 1}`), compatível com o original.
class PersistedSlot {
  final KeyValueStorage? _storage;
  final String key;
  final int version;

  PersistedSlot(this._storage, this.key, {this.version = 1});

  /// Estado salvo, ou mapa vazio se não houver nada legível.
  Map<String, Object?> read() {
    final storage = _storage;
    if (storage == null) return const {};
    try {
      final raw = storage.read(key);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final state = decoded['state'];
      if (state is! Map) return const {};
      return state.map((k, v) => MapEntry(k.toString(), v));
    } catch (_) {
      // Armazenamento indisponível (modo privado, política do navegador) ou
      // conteúdo corrompido: segue com os valores padrão.
      return const {};
    }
  }

  /// Mescla [values] ao estado salvo.
  void write(Map<String, Object?> values) {
    final storage = _storage;
    if (storage == null) return;
    try {
      final next = {...read(), ...values};
      storage.write(key, jsonEncode({'state': next, 'version': version}));
    } catch (_) {
      // Mesmo motivo de [read]: a preferência só deixa de persistir.
    }
  }

  void clear() {
    try {
      _storage?.remove(key);
    } catch (_) {}
  }
}

/// Acesso às chaves persistidas conforme a [VLibrasPersistence].
class PreferenceStore {
  final VLibrasPersistence options;
  final KeyValueStorage? _storage;

  /// [fallbackStorage] é o `localStorage` quando a configuração não traz um
  /// armazenamento próprio.
  PreferenceStore(this.options, {KeyValueStorage? fallbackStorage})
      : _storage =
            options.enabled ? (options.storage ?? fallbackStorage) : null;

  bool get isEnabled => _storage != null;

  PersistedSlot slot(PersistedKey key) =>
      PersistedSlot(_storage, options.keyFor(key));

  /// Texto bruto de uma chave (o tema é gravado sem envelope JSON).
  String? readRaw(PersistedKey key) {
    try {
      return _storage?.read(options.keyFor(key));
    } catch (_) {
      return null;
    }
  }

  void writeRaw(PersistedKey key, String value) {
    try {
      _storage?.write(options.keyFor(key), value);
    } catch (_) {}
  }

  /// Indica se o painel estava aberto na visita anterior e deve reabrir.
  bool shouldRestoreOpen() {
    if (!isEnabled || !options.restoreOpenState) return false;
    return slot(PersistedKey.widget).read()['isOpen'] == true;
  }
}
