// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'config.dart';
import 'http.dart';
import 'persistence.dart';
import 'reactive.dart';

/// Situação do consentimento de coleta.
enum ConsentStatus { pending, accepted, declined }

/// Consentimento persistido (`use-consent.store.ts`, chave `@vlibras-consent`).
class ConsentState {
  final Signal<ConsentStatus> status;
  final PersistedSlot? _slot;

  ConsentState({PersistedSlot? slot})
      : _slot = slot,
        status = Signal(_read(slot));

  static ConsentStatus _read(PersistedSlot? slot) {
    final raw = slot?.read()['status'];
    for (final s in ConsentStatus.values) {
      if (s.name == raw) return s;
    }
    return ConsentStatus.pending;
  }

  void accept() => _set(ConsentStatus.accepted);
  void decline() => _set(ConsentStatus.declined);

  void _set(ConsentStatus value) {
    status.value = value;
    _slot?.write({'status': value.name});
  }
}

/// Contexto anexado aos eventos (`posthogg._getContext`).
class AnalyticsContext {
  final String host;
  final String origin;
  const AnalyticsContext({required this.host, required this.origin});
}

/// Coletor de eventos de uso.
abstract interface class Analytics {
  /// `true` se o banner de consentimento deve aparecer.
  bool get needsConsent;

  void trackLoad();
  void trackEvent(String name, [Map<String, Object?> properties]);
}

/// Não coleta nada (padrão).
class NoopAnalytics implements Analytics {
  const NoopAnalytics();

  @override
  bool get needsConsent => false;

  @override
  void trackLoad() {}

  @override
  void trackEvent(String name, [Map<String, Object?> properties = const {}]) {}
}

/// Envia eventos à API de captura do PostHog (`POST /i/v0/e/`).
///
/// Diferença em relação ao original: não baixa o `posthog-js` de um CDN.
/// O original fazia `import()` de `cdn.jsdelivr.net/npm/posthog-js`, ou seja,
/// executava código de terceiros na página hospedeira; aqui só sai um JSON
/// com o evento, e só depois do consentimento. O `distinct_id` é aleatório
/// e vive na memória (equivale a `persistence: "memory"`).
class PostHogAnalytics implements Analytics {
  final VLibrasAnalytics options;
  final HttpTransport transport;
  final ConsentState consent;
  final AnalyticsContext Function() context;
  final Duration timeout;
  final Random _random;

  late final String distinctId = _randomId();

  PostHogAnalytics({
    required this.options,
    required this.transport,
    required this.consent,
    required this.context,
    this.timeout = const Duration(seconds: 10),
    Random? random,
  }) : _random = random ?? Random.secure();

  bool get _allowed =>
      options.enabled &&
      (!options.requireConsent ||
          consent.status.value == ConsentStatus.accepted);

  @override
  bool get needsConsent =>
      options.enabled &&
      options.requireConsent &&
      consent.status.value == ConsentStatus.pending;

  @override
  void trackLoad() {
    if (!_allowed) return;
    if (_random.nextDouble() >= options.samplingRate) return;
    trackEvent('widget_initialized', {'sampling_rate': options.samplingRate});
  }

  @override
  void trackEvent(String name, [Map<String, Object?> properties = const {}]) {
    if (!_allowed) return;
    final ctx = context();
    final body = jsonEncode({
      'api_key': options.projectToken,
      'event': name,
      'distinct_id': distinctId,
      'properties': {
        'host': ctx.host,
        'origin': ctx.origin,
        ...properties,
        r'$process_person_profile': false,
      },
    });
    unawaited(transport
        .send(HttpRequestData(
          method: 'POST',
          uri: options.host.resolve('/i/v0/e/'),
          headers: const {'Content-Type': 'application/json'},
          body: body,
          timeout: timeout,
        ))
        .then((_) {}, onError: (Object _) {}));
  }

  String _randomId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

/// Cria o coletor conforme a configuração.
Analytics createAnalytics({
  required VLibrasAnalytics options,
  required HttpTransport transport,
  required ConsentState consent,
  required AnalyticsContext Function() context,
}) {
  if (!options.enabled) return const NoopAnalytics();
  return PostHogAnalytics(
    options: options,
    transport: transport,
    consent: consent,
    context: context,
  );
}
