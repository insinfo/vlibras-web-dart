// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

/// Permite abortar uma requisição em andamento.
class CancelToken {
  final Completer<void> _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  /// Completa quando [cancel] é chamado.
  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) _completer.complete();
  }
}

/// Requisição independente de plataforma.
class HttpRequestData {
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;
  final CancelToken? cancelToken;

  const HttpRequestData({
    required this.method,
    required this.uri,
    this.headers = const {},
    this.body,
    required this.timeout,
    this.cancelToken,
  });
}

/// Resposta já lida como texto.
class HttpResponseData {
  final int status;
  final String body;
  const HttpResponseData(this.status, this.body);

  bool get ok => status >= 200 && status < 300;
}

/// Por que a requisição não chegou a ter resposta.
enum TransportFailureKind { timeout, aborted, network }

class TransportException implements Exception {
  final TransportFailureKind kind;
  final Object? cause;
  const TransportException(this.kind, [this.cause]);

  @override
  String toString() => 'TransportException(${kind.name}, $cause)';
}

/// Porta de saída de rede. No navegador é o `fetch`; nos testes, um fake.
///
/// Toda requisição do widget passa por aqui, o que torna possível auditar (e
/// testar) exatamente o que sai do navegador.
abstract interface class HttpTransport {
  /// Lança [TransportException] em timeout, cancelamento ou falha de rede.
  Future<HttpResponseData> send(HttpRequestData request);
}
