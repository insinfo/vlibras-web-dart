// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../core/http.dart';

/// [HttpTransport] sobre o `fetch` do navegador.
///
/// Por padrão não envia cookies (`credentials: omit`) nem o cabeçalho
/// `Referer` (`referrerPolicy: no-referrer`). O original usava os padrões do
/// navegador, que mandam ao tradutor a URL da página — numa área restrita
/// ela pode conter número de processo ou outro identificador.
class FetchTransport implements HttpTransport {
  /// `omit`, `same-origin` ou `include`.
  final String credentials;

  /// Valor de `referrerPolicy` do `fetch`.
  final String referrerPolicy;

  const FetchTransport({
    this.credentials = 'omit',
    this.referrerPolicy = 'no-referrer',
  });

  @override
  Future<HttpResponseData> send(HttpRequestData request) async {
    final controller = web.AbortController();
    var timedOut = false;
    final timer = Timer(request.timeout, () {
      timedOut = true;
      controller.abort();
    });
    final token = request.cancelToken;
    if (token != null) {
      if (token.isCancelled) {
        timer.cancel();
        throw const TransportException(TransportFailureKind.aborted);
      }
      unawaited(token.whenCancelled.then((_) => controller.abort()));
    }

    final headers = web.Headers();
    request.headers.forEach((k, v) => headers.append(k, v));

    final init = web.RequestInit(
      method: request.method,
      headers: headers,
      credentials: credentials,
      referrerPolicy: referrerPolicy,
      mode: 'cors',
      cache: 'no-store',
      signal: controller.signal,
    );
    final body = request.body;
    if (body != null) init.body = body.toJS;

    try {
      final response =
          await web.window.fetch(request.uri.toString().toJS, init).toDart;
      final text = (await response.text().toDart).toDart;
      return HttpResponseData(response.status, text);
    } catch (e) {
      if (timedOut) {
        throw TransportException(TransportFailureKind.timeout, e);
      }
      if (token?.isCancelled ?? false) {
        throw TransportException(TransportFailureKind.aborted, e);
      }
      throw TransportException(TransportFailureKind.network, e);
    } finally {
      timer.cancel();
    }
  }
}
