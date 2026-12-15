// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:convert';

import 'config.dart';
import 'errors.dart';
import 'http.dart';
import 'trie.dart';

/// Resultado de uma tradução.
sealed class TranslationResult {
  const TranslationResult();
}

final class TranslationSuccess extends TranslationResult {
  final String text;
  final String gloss;
  const TranslationSuccess(this.text, this.gloss);
}

/// Um pedido mais recente substituiu este (o original descarta em silêncio).
final class TranslationSuperseded extends TranslationResult {
  const TranslationSuperseded();
}

final class TranslationFailure extends TranslationResult {
  final VLibrasErrorCode code;
  final Object? cause;
  const TranslationFailure(this.code, [this.cause]);
}

/// Resultado genérico das demais chamadas.
sealed class ApiResult<T> {
  const ApiResult();
}

final class ApiSuccess<T> extends ApiResult<T> {
  final T data;
  const ApiSuccess(this.data);
}

final class ApiFailure<T> extends ApiResult<T> {
  final VLibrasErrorCode code;
  final Object? cause;
  const ApiFailure(this.code, [this.cause]);
}

/// Categoria do dicionário (`GET {repositório}/tags`).
class DictionaryCategory {
  final int id;
  final bool active;
  final String name;
  final String? description;
  final String? url;

  const DictionaryCategory({
    required this.id,
    required this.active,
    required this.name,
    this.description,
    this.url,
  });

  factory DictionaryCategory.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    return DictionaryCategory(
      id: id is int ? id : int.tryParse('$id') ?? 0,
      active: json['active'] == true,
      name: '${json['name'] ?? ''}',
      description: json['description'] as String?,
      url: json['url'] as String?,
    );
  }
}

/// Avaliação de uma tradução (`POST review`).
class TranslationReview {
  final String text;
  final String translation;
  final String review;
  final bool good;

  const TranslationReview({
    required this.text,
    required this.translation,
    required this.review,
    required this.good,
  });

  Map<String, Object?> toJson() => {
        'text': text,
        'translation': translation,
        'review': review,
        'rating': good ? 'good' : 'bad',
      };
}

/// Cliente dos serviços do VLibras (port de `src/core/actions/index.ts` e
/// `src/widget/screens/dictionary/actions/index.ts`).
///
/// Não aplica regra de privacidade: quem chama [translate] já passou o
/// texto pelas exclusões e pelo `beforeTranslate`.
class VLibrasApiClient {
  final HttpTransport transport;
  final VLibrasEndpoints endpoints;
  final Duration timeout;

  int _latestTranslateId = 0;
  CancelToken? _activeTranslate;

  VLibrasApiClient({
    required this.transport,
    required this.endpoints,
    this.timeout = const Duration(seconds: 10),
  });

  /// Envia [text] ao tradutor. Um novo pedido aborta o anterior, que
  /// resolve com [TranslationSuperseded].
  Future<TranslationResult> translate(String text) async {
    _activeTranslate?.cancel();
    final requestId = ++_latestTranslateId;
    final token = CancelToken();
    _activeTranslate = token;

    try {
      final response = await transport.send(HttpRequestData(
        method: 'POST',
        uri: endpoints.translate,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'text': text}),
        timeout: timeout,
        cancelToken: token,
      ));

      if (requestId != _latestTranslateId) {
        return const TranslationSuperseded();
      }
      if (!response.ok) {
        return TranslationFailure(
            VLibrasErrorCode.translationError, 'HTTP ${response.status}');
      }

      final gloss = parseTranslationBody(response.body);
      if (gloss.isEmpty) {
        return const TranslationFailure(VLibrasErrorCode.translationEmptyError);
      }
      return TranslationSuccess(text, gloss);
    } on TransportException catch (e) {
      if (requestId != _latestTranslateId) {
        return const TranslationSuperseded();
      }
      if (e.kind == TransportFailureKind.timeout) {
        return TranslationFailure(VLibrasErrorCode.translationTimeoutError, e);
      }
      return TranslationFailure(VLibrasErrorCode.translationError, e);
    } catch (e) {
      if (requestId != _latestTranslateId) {
        return const TranslationSuperseded();
      }
      return TranslationFailure(VLibrasErrorCode.translationError, e);
    } finally {
      if (identical(_activeTranslate, token)) _activeTranslate = null;
    }
  }

  /// Aborta a tradução em andamento, se houver.
  void cancelPendingTranslation() {
    _latestTranslateId++;
    _activeTranslate?.cancel();
    _activeTranslate = null;
  }

  /// Interpreta a resposta do tradutor: texto puro ou JSON com `traducao`.
  static String parseTranslationBody(String body) {
    final raw = body.trim();
    if (raw.isEmpty) return '';
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['traducao'] is String) {
        return (decoded['traducao'] as String).trim();
      }
      if (decoded is String) return decoded.trim();
    } on FormatException {
      // Resposta em texto puro (formato histórico do tradutor).
    }
    return raw;
  }

  /// Baixa a árvore de sinais do dicionário.
  Future<ApiResult<SignTrie>> fetchSigns() async {
    return _getJson(endpoints.signs, (json) {
      if (json is! Map) throw const FormatException('trie inválida');
      return SignTrie.fromJson(json.cast<String, Object?>());
    });
  }

  /// Lista as categorias ativas do dicionário (sem a `INDEFINIDO`).
  Future<ApiResult<List<DictionaryCategory>>> fetchCategories() async {
    final uri = _join(endpoints.dictionaryCategories, 'tags');
    return _getJson(uri, (json) {
      if (json is! List) throw const FormatException('lista esperada');
      return json
          .whereType<Map<Object?, Object?>>()
          .map((m) => DictionaryCategory.fromJson(m.cast<String, Object?>()))
          .where((c) => c.name != 'INDEFINIDO')
          .toList();
    });
  }

  /// Sinais de uma categoria.
  Future<ApiResult<List<String>>> fetchCategorySigns(String category) async {
    final base = _join(endpoints.dictionaryCategories, 'tagsigns');
    final uri = base.replace(queryParameters: {
      ...base.queryParameters,
      'tag': category,
    });
    return _getJson(uri, (json) {
      final signs = json is Map ? json['signs'] : null;
      if (signs is! List) throw const FormatException('campo signs ausente');
      return signs
          .whereType<String>()
          .where((s) => s != '1S_FARTAR1S' && s != '2S_ESCOLHER__1S')
          .toList();
    });
  }

  /// Envia a avaliação de uma tradução.
  Future<ApiResult<void>> sendReview(TranslationReview review) async {
    try {
      final response = await transport.send(HttpRequestData(
        method: 'POST',
        uri: endpoints.review,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(review.toJson()),
        timeout: timeout,
      ));
      if (!response.ok) {
        return ApiFailure(
            VLibrasErrorCode.sendReviewError, 'HTTP ${response.status}');
      }
      return const ApiSuccess(null);
    } on TransportException catch (e) {
      return ApiFailure(
          e.kind == TransportFailureKind.timeout
              ? VLibrasErrorCode.sendReviewTimeoutError
              : VLibrasErrorCode.sendReviewError,
          e);
    } catch (e) {
      return ApiFailure(VLibrasErrorCode.sendReviewError, e);
    }
  }

  Future<ApiResult<T>> _getJson<T>(
      Uri uri, T Function(Object? json) parse) async {
    try {
      final response = await transport
          .send(HttpRequestData(method: 'GET', uri: uri, timeout: timeout));
      if (!response.ok) {
        return ApiFailure(
            VLibrasErrorCode.signsError, 'HTTP ${response.status}');
      }
      if (response.body.trim().isEmpty) {
        return const ApiFailure(VLibrasErrorCode.signsEmptyError);
      }
      return ApiSuccess(parse(jsonDecode(response.body)));
    } on TransportException catch (e) {
      return ApiFailure(
          e.kind == TransportFailureKind.timeout
              ? VLibrasErrorCode.signsTimeoutError
              : VLibrasErrorCode.signsError,
          e);
    } catch (e) {
      return ApiFailure(VLibrasErrorCode.signsError, e);
    }
  }

  static Uri _join(Uri base, String segment) =>
      ensureTrailingSlash(base).resolve(segment);
}
