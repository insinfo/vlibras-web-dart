import 'dart:async';

import 'package:vlibras/vlibras_core.dart';

/// Transporte falso: registra tudo o que "sairia do navegador".
class FakeTransport implements HttpTransport {
  final List<HttpRequestData> requests = [];

  /// Resposta por requisição; o padrão devolve 200 com corpo vazio.
  FutureOr<HttpResponseData> Function(HttpRequestData request) handler;

  FakeTransport([FutureOr<HttpResponseData> Function(HttpRequestData)? handler])
      : handler = handler ?? ((_) => const HttpResponseData(200, ''));

  /// Corpos de todas as requisições enviadas, para varrer vazamentos.
  Iterable<String> get bodies => requests.map((r) => r.body ?? '');

  @override
  Future<HttpResponseData> send(HttpRequestData request) async {
    requests.add(request);
    final token = request.cancelToken;
    final response = Future.sync(() => handler(request));
    if (token == null) return response;
    return Future.any([
      response,
      token.whenCancelled.then<HttpResponseData>(
          (_) => throw const TransportException(TransportFailureKind.aborted)),
    ]);
  }
}
