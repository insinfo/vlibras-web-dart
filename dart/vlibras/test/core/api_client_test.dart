@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';

import 'package:test/test.dart';
import 'package:vlibras/vlibras_core.dart';

import '../support/fake_transport.dart';

VLibrasApiClient client(FakeTransport t) => VLibrasApiClient(
    transport: t,
    endpoints: VLibrasEndpoints.production,
    timeout: const Duration(seconds: 3));

void main() {
  group('translate', () {
    test('envia POST JSON com o texto e devolve a glosa em texto puro',
        () async {
      final t =
          FakeTransport((_) => const HttpResponseData(200, 'OLÁ BOM DIA'));
      final r = await client(t).translate('Olá, bom dia');
      expect(r, isA<TranslationSuccess>());
      expect((r as TranslationSuccess).gloss, 'OLÁ BOM DIA');

      final req = t.requests.single;
      expect(req.method, 'POST');
      expect(req.uri.toString(), 'https://traducao2.vlibras.gov.br/translate');
      expect(req.headers['Content-Type'], 'application/json');
      expect(jsonDecode(req.body!), {'text': 'Olá, bom dia'});
      expect(req.timeout, const Duration(seconds: 3));
    });

    test('aceita resposta JSON com traducao', () async {
      final t = FakeTransport(
          (_) => const HttpResponseData(200, '{"traducao":"CASA"}'));
      final r = await client(t).translate('casa') as TranslationSuccess;
      expect(r.gloss, 'CASA');
    });

    test('parse da resposta', () {
      expect(VLibrasApiClient.parseTranslationBody(' X Y '), 'X Y');
      expect(VLibrasApiClient.parseTranslationBody('"X"'), 'X');
      expect(
          VLibrasApiClient.parseTranslationBody('{"outro":1}'), '{"outro":1}');
      expect(VLibrasApiClient.parseTranslationBody(''), '');
    });

    test('erro http vira falha de traducao', () async {
      final t = FakeTransport((_) => const HttpResponseData(503, 'x'));
      final r = await client(t).translate('a') as TranslationFailure;
      expect(r.code, VLibrasErrorCode.translationError);
    });

    test('corpo vazio vira falha de dado vazio', () async {
      final t = FakeTransport((_) => const HttpResponseData(200, '  '));
      final r = await client(t).translate('a') as TranslationFailure;
      expect(r.code, VLibrasErrorCode.translationEmptyError);
    });

    test('timeout do transporte vira erro de timeout', () async {
      final t = FakeTransport(
          (_) => throw const TransportException(TransportFailureKind.timeout));
      final r = await client(t).translate('a') as TranslationFailure;
      expect(r.code, VLibrasErrorCode.translationTimeoutError);
    });

    test('pedido novo aborta o anterior, que resolve como substituido',
        () async {
      final first = Completer<HttpResponseData>();
      var calls = 0;
      final t = FakeTransport((_) {
        calls++;
        return calls == 1 ? first.future : const HttpResponseData(200, 'B');
      });
      final c = client(t);
      final a = c.translate('primeiro');
      final b = c.translate('segundo');
      expect(t.requests.first.cancelToken!.isCancelled, isTrue);
      expect(await a, isA<TranslationSuperseded>());
      expect((await b as TranslationSuccess).gloss, 'B');
    });

    test('cancelPendingTranslation aborta a requisicao', () async {
      final never = Completer<HttpResponseData>();
      final t = FakeTransport((_) => never.future);
      final c = client(t);
      final a = c.translate('x');
      c.cancelPendingTranslation();
      expect(await a, isA<TranslationSuperseded>());
    });
  });

  group('dicionario', () {
    test('fetchSigns monta a trie', () async {
      final t = FakeTransport((_) => const HttpResponseData(
          200,
          '{"root":{"children":{"A":{"children":{"B":{"children":{},"end":true}},'
          '"end":true}},"end":false}}'));
      final r = await client(t).fetchSigns() as ApiSuccess<SignTrie>;
      expect(r.data.searchSigns(), ['A', 'AB']);
      expect(t.requests.single.method, 'GET');
    });

    test('fetchCategories descarta INDEFINIDO', () async {
      final t = FakeTransport((_) => const HttpResponseData(200,
          '[{"id":2,"active":true,"name":"NÚMEROS"},{"id":1,"active":true,"name":"INDEFINIDO"}]'));
      final r = await client(t).fetchCategories()
          as ApiSuccess<List<DictionaryCategory>>;
      expect(r.data.map((c) => c.name), ['NÚMEROS']);
      expect(t.requests.single.uri.toString(),
          'https://repositorio.vlibras.gov.br/api/tags');
    });

    test('fetchCategorySigns filtra os sinais quebrados do original', () async {
      final t = FakeTransport((_) => const HttpResponseData(
          200, '{"signs":["CASA","1S_FARTAR1S","2S_ESCOLHER__1S"]}'));
      final r = await client(t).fetchCategorySigns('CASA & LAR')
          as ApiSuccess<List<String>>;
      expect(r.data, ['CASA']);
      expect(t.requests.single.uri.queryParameters['tag'], 'CASA & LAR');
    });

    test('falha de rede vira erro de sinais', () async {
      final t = FakeTransport(
          (_) => throw const TransportException(TransportFailureKind.network));
      final r = await client(t).fetchSigns() as ApiFailure<SignTrie>;
      expect(r.code, VLibrasErrorCode.signsError);
    });
  });

  test('sendReview envia a avaliacao', () async {
    final t = FakeTransport();
    final r = await client(t).sendReview(const TranslationReview(
        text: 'a', translation: 'A', review: 'B', good: false));
    expect(r, isA<ApiSuccess<void>>());
    expect(jsonDecode(t.requests.single.body!),
        {'text': 'a', 'translation': 'A', 'review': 'B', 'rating': 'bad'});
  });
}
