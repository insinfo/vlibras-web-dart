@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:test/test.dart';
import 'package:vlibras/src/web/dom/listeners.dart';
import 'package:vlibras/vlibras.dart';
import 'package:web/web.dart' as web;

import '../support/fake_transport.dart';

/// Textos que nunca podem sair do navegador.
const _segredos = [
  'SEGREDO-CLASSE',
  'SEGREDO-SELETOR',
  'SEGREDO-PREDICADO',
  'SEGREDO-SELECAO',
  'SEGREDO-FORM',
];

const _pagina = '''
<main id="pagina-teste">
  <p id="publico">Olá, bom dia</p>
  <p id="ignorado" class="vlibras-ignore"><span id="ignorado-filho">SEGREDO-CLASSE</span></p>
  <div class="sigiloso"><b id="seletor-filho">SEGREDO-SELETOR</b></div>
  <div id="predicado"><i id="predicado-filho">SEGREDO-PREDICADO</i></div>
  <p id="misto">Texto livre <span class="vlibras-ignore">SEGREDO-SELECAO</span> e fim</p>
  <section id="pai">Inicio <span class="vlibras-ignore">SEGREDO-FORM</span> final</section>
  <p id="glosa" data-vlibras-gloss="CASA">ignorado</p>
</main>
''';

web.Element _el(String id) => web.document.getElementById(id)!;

/// Mensagens que o player falso ecoou (o que chegaria ao Unity).
class _PlayerEcho {
  final List<Map<String, Object?>> messages = [];
  late final JSFunction _fn;

  _PlayerEcho() {
    _fn = ((web.MessageEvent e) {
      final data = e.data.dartify();
      if (data is Map && data['type'] == 'fake_player_echo') {
        messages.add(Map<String, Object?>.from(data['message']! as Map));
      }
    }).toJS;
    web.window.addEventListener('message', _fn);
  }

  Iterable<Object?> playedGlosses() => messages
      .where((m) => m['type'] == 'unity' && m['method'] == 'playNow')
      .map((m) => m['params']);

  void dispose() => web.window.removeEventListener('message', _fn);
}

Future<void> _until(bool Function() condition,
    {Duration timeout = const Duration(seconds: 5)}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('condição não atingida em $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

int _count(String selector) => web.document.querySelectorAll(selector).length;

void main() {
  late FakeTransport transport;
  late VLibras vlibras;
  late _PlayerEcho echo;
  late List<VLibrasEvent> events;
  late int scriptsBefore;
  late int stylesBefore;

  setUp(() {
    scriptsBefore = _count('script');
    stylesBefore = _count('style');
    final holder = web.document.createElement('div')
      ..id = 'holder'
      ..innerHTML = _pagina.toJS;
    web.document.body!.append(holder);

    transport = FakeTransport((request) {
      if (request.uri.path.endsWith('/translate')) {
        final text = (jsonDecode(request.body!) as Map)['text'] as String;
        return HttpResponseData(200, text.toUpperCase());
      }
      return const HttpResponseData(200, '');
    });
    echo = _PlayerEcho();
    events = [];
    vlibras = VLibras(
      config: VLibrasConfig(
        assetsUrl: Uri.base.resolve('assets_inexistentes/'),
        playerUrl: Uri.base.resolve('fake_player.html'),
        persistence: const VLibrasPersistence.none(),
        exclusion: const VLibrasExclusion(selectors: ['.sigiloso']),
        playWelcome: false,
      ),
      excludeElement: (el) => el.id == 'predicado',
      transport: transport,
      storage: MemoryStorage(),
    );
    vlibras.events.listen(events.add);
  });

  tearDown(() {
    vlibras.dispose();
    echo.dispose();
    web.document.getElementById('holder')?.remove();
    web.window.getSelection()?.removeAllRanges();
  });

  Future<void> openAndLoad() async {
    vlibras.init();
    vlibras.open();
    await vlibras.onPlayerLoaded.first.timeout(const Duration(seconds: 10));
    await _until(() => echo.messages.isNotEmpty);
  }

  Iterable<HttpRequestData> translateRequests() =>
      transport.requests.where((r) => r.uri.path.endsWith('/translate'));

  void expectNoSecretsSent() {
    for (final r in transport.requests) {
      final payload = '${r.uri} ${r.body ?? ''} ${r.headers}';
      for (final s in _segredos) {
        expect(payload, isNot(contains(s)),
            reason: 'texto de elemento excluído vazou para ${r.uri}');
      }
    }
    for (final m in echo.messages) {
      for (final s in _segredos) {
        expect(jsonEncode(m), isNot(contains(s)),
            reason: 'texto de elemento excluído chegou ao player');
      }
    }
  }

  test('init monta o botao de acesso e o open carrega o player', () async {
    vlibras.init();
    expect(_count('#vlibras-access-wrapper'), 1);
    expect(_count('#vlibras-app-root'), 0,
        reason: 'o painel só é montado no open');
    await openAndLoad();
    expect(vlibras.isOpen, isTrue);
    expect(vlibras.isPlayerLoaded, isTrue);
    expect(_count('#vlibras-app-root'), 1);
    expect(events.whereType<VLibrasOpened>(), hasLength(1));
  });

  test('clique em texto publico traduz e toca no avatar', () async {
    await openAndLoad();
    (_el('publico') as web.HTMLElement).click();
    await _until(() => echo.playedGlosses().contains('OLÁ, BOM DIA'));
    expect(translateRequests(), hasLength(1));
    expect(translateRequests().single.body, contains('Olá, bom dia'));
    expect(translateRequests().single.headers.containsKey('cookie'), isFalse);
    expect(events.whereType<VLibrasTranslationCompleted>(), hasLength(1));
  });

  test('texto de elemento excluido nunca chega ao cliente http', () async {
    await openAndLoad();
    for (final id in [
      'ignorado',
      'ignorado-filho',
      'seletor-filho',
      'predicado',
      'predicado-filho',
    ]) {
      (_el(id) as web.HTMLElement).click();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(translateRequests(), isEmpty);
    expect(
        events
            .whereType<VLibrasTranslationBlocked>()
            .where((e) => e.reason == TranslationBlockReason.excludedElement),
        hasLength(5));
    expectNoSecretsSent();
  });

  test('clique no pai pula o filho excluido', () async {
    await openAndLoad();
    (_el('pai') as web.HTMLElement).click();
    await _until(() => translateRequests().isNotEmpty);
    expect(translateRequests().single.body, contains('Inicio'));
    expect(translateRequests().single.body, contains('final'));
    expectNoSecretsSent();
  });

  test('selecao sobre trecho excluido envia so o texto permitido', () async {
    await openAndLoad();
    final misto = _el('misto');
    final range = web.document.createRange()..selectNodeContents(misto);
    web.window.getSelection()!
      ..removeAllRanges()
      ..addRange(range);
    (misto as web.HTMLElement).click();
    await _until(() => translateRequests().isNotEmpty);
    final body = translateRequests().single.body!;
    expect(body, contains('Texto livre'));
    expect(body, contains('e fim'));
    expectNoSecretsSent();
  });

  test('beforeTranslate que cancela impede a requisicao', () async {
    vlibras.dispose();
    vlibras = VLibras(
      config: VLibrasConfig(
        assetsUrl: Uri.base.resolve('assets_inexistentes/'),
        playerUrl: Uri.base.resolve('fake_player.html'),
        persistence: const VLibrasPersistence.none(),
        playWelcome: false,
        beforeTranslate: (_) => null,
      ),
      transport: transport,
      storage: MemoryStorage(),
    );
    vlibras.events.listen(events.add);
    await openAndLoad();
    (_el('publico') as web.HTMLElement).click();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(translateRequests(), isEmpty);
    expect(events.whereType<VLibrasTranslationBlocked>().single.reason,
        TranslationBlockReason.cancelledByHook);
  });

  test('disable para a captura e nada e enviado', () async {
    await openAndLoad();
    vlibras.disable();
    expect(vlibras.isOpen, isFalse);
    expect(_count('#vlibras-access-wrapper'), 1);
    (_el('publico') as web.HTMLElement).click();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(translateRequests(), isEmpty);
    expect(await vlibras.translate('Olá'), isNull);
    expect(translateRequests(), isEmpty);
    vlibras.enable();
    vlibras.open();
    expect(vlibras.isOpen, isTrue);
  });

  test('close mantem o player e reabre sem recarregar', () async {
    await openAndLoad();
    final iframe = web.document
        .getElementById('vlibras-app-root')!
        .shadowRoot!
        .querySelector('iframe');
    vlibras.close();
    expect(vlibras.isOpen, isFalse);
    expect(events.whereType<VLibrasClosed>(), hasLength(1));
    vlibras.toggle();
    expect(vlibras.isOpen, isTrue);
    final again = web.document
        .getElementById('vlibras-app-root')!
        .shadowRoot!
        .querySelector('iframe');
    expect(again.strictEquals(iframe).toDart, isTrue);
  });

  test('dispose remove todos os nos listeners e estilos do widget', () async {
    final globalBefore = ListenerRegistry.globalActiveCount;
    await openAndLoad();
    (_el('publico') as web.HTMLElement).click();
    await _until(() => translateRequests().isNotEmpty);
    expect(vlibras.activeListeners, greaterThan(0));

    vlibras.dispose();

    expect(vlibras.lifecycle, VLibrasLifecycle.disposed);
    expect(vlibras.activeListeners, 0);
    expect(ListenerRegistry.globalActiveCount, globalBefore);
    expect(_count('#vlibras-app-root'), 0);
    expect(_count('#vlibras-access-wrapper'), 0);
    expect(_count('iframe'), 0);
    expect(_count('[data-vlibras]'), 0);
    expect(_count('style'), stylesBefore);
    expect(_count('script'), scriptsBefore);
    expect(_count('.vlibras--hover, .vlibras--active'), 0);
    expect(web.document.body!.hasAttribute('data-vlibras-expanded'), isFalse);
    expect(web.document.documentElement!.hasAttribute('data-vlibras-status'),
        isFalse);
    expect(() => vlibras.open(), throwsStateError);

    // Depois do dispose, cliques na página não geram requisição nenhuma.
    final before = transport.requests.length;
    (_el('publico') as web.HTMLElement).click();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(transport.requests.length, before);
  });
}
