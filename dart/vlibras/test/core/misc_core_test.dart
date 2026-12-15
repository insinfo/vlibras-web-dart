@TestOn('vm')
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:vlibras/vlibras_core.dart';

import '../support/fake_transport.dart';

void main() {
  group('persistencia', () {
    test('formato compativel com o zustand persist do original', () {
      final storage = MemoryStorage();
      final prefs = PreferenceStore(const VLibrasPersistence.localStorage(),
          fallbackStorage: storage);
      final widget = WidgetState(slot: prefs.slot(PersistedKey.widget));
      widget.isOpen.value = true;
      widget.opacity.value = 0.5;
      widget.persist();
      final raw = storage.read('@vlibras-widget')!;
      expect(jsonDecode(raw), {
        'state': {'isOpen': true, 'opacity': 0.5},
        'version': 1
      });
      // O loader original reabre procurando exatamente este trecho.
      expect(raw.contains('"isOpen":true'), isTrue);
      expect(prefs.shouldRestoreOpen(), isTrue);
    });

    test('none nao le nem grava e nunca reabre', () {
      final storage = MemoryStorage()
        ..write('@vlibras-widget', '{"state":{"isOpen":true},"version":1}');
      final prefs = PreferenceStore(const VLibrasPersistence.none(),
          fallbackStorage: storage);
      expect(prefs.isEnabled, isFalse);
      expect(prefs.shouldRestoreOpen(), isFalse);
      WidgetState(slot: prefs.slot(PersistedKey.widget))
        ..isOpen.value = false
        ..persist();
      expect(storage.read('@vlibras-widget'), contains('"isOpen":true'));
    });

    test('prefixo proprio e sem reabertura', () {
      final storage = MemoryStorage();
      const options = VLibrasPersistence.localStorage(
          keyPrefix: 'portal-vlibras', restoreOpenState: false);
      final prefs = PreferenceStore(options, fallbackStorage: storage);
      prefs.slot(PersistedKey.widget).write({'isOpen': true});
      expect(storage.snapshot.keys, ['portal-vlibras-widget']);
      expect(prefs.shouldRestoreOpen(), isFalse);
    });

    test('conteudo corrompido cai nos padroes', () {
      final storage = MemoryStorage()..write('@vlibras-widget', '{oops');
      final prefs = PreferenceStore(const VLibrasPersistence.localStorage(),
          fallbackStorage: storage);
      expect(prefs.slot(PersistedKey.widget).read(), isEmpty);
    });

    test('tema persiste em texto puro', () {
      final storage = MemoryStorage();
      final prefs = PreferenceStore(const VLibrasPersistence.localStorage(),
          fallbackStorage: storage);
      ThemeState(prefs).toggle();
      expect(storage.read('@vlibras-theme'), 'dark');
      expect(ThemeState(prefs).isDark, isTrue);
    });
  });

  group('analytics', () {
    AnalyticsContext ctx() => const AnalyticsContext(
        host: 'portal.local', origin: 'https://portal.local/');

    test('desligado nao envia nada nem pede consentimento', () {
      final t = FakeTransport();
      final a = createAnalytics(
          options: const VLibrasAnalytics.disabled(),
          transport: t,
          consent: ConsentState(),
          context: ctx);
      a.trackEvent('x');
      a.trackLoad();
      expect(a.needsConsent, isFalse);
      expect(t.requests, isEmpty);
    });

    test('opt-in espera o consentimento', () async {
      final t = FakeTransport();
      final consent = ConsentState();
      final a = createAnalytics(
          options: VLibrasAnalytics.postHog(projectToken: 'phc_x'),
          transport: t,
          consent: consent,
          context: ctx);
      expect(a.needsConsent, isTrue);
      a.trackEvent('antes');
      expect(t.requests, isEmpty);
      consent.accept();
      a.trackEvent('depois', {'k': 1});
      await Future<void>.delayed(Duration.zero);
      final body = jsonDecode(t.requests.single.body!) as Map;
      expect(body['event'], 'depois');
      expect(body['api_key'], 'phc_x');
      expect((body['properties'] as Map)['k'], 1);
      expect(t.requests.single.uri.path, '/i/v0/e/');
    });

    test('recusa bloqueia', () {
      final t = FakeTransport();
      final consent = ConsentState()..decline();
      final a = createAnalytics(
          options: VLibrasAnalytics.postHog(projectToken: 'phc_x'),
          transport: t,
          consent: consent,
          context: ctx);
      a.trackEvent('x');
      expect(a.needsConsent, isFalse);
      expect(t.requests, isEmpty);
    });
  });

  group('dicionario', () {
    test('agrupa por letra, numeros em #', () {
      final g = groupByAlphabet(['BOLA', '1', 'ÁRVORE', 'AVIÃO', 'BANCO']);
      // Como no original, palavras iniciadas por letra acentuada ficam fora
      // do índice (o alfabeto só tem A-Z e #).
      expect(g.map((e) => e.letter), ['#', 'A', 'B']);
      expect(g.firstWhere((e) => e.letter == 'A').items, ['AVIÃO']);
      expect(g.firstWhere((e) => e.letter == 'B').items, ['BANCO', 'BOLA']);
    });

    test('agrupa verbos com conjugacao na ordem', () {
      final g = groupVerbs([
        '1S_AJUDAR_2S',
        'AJUDAR',
        '2S_AJUDAR_1S',
        'AJUDAR&SOCORRER',
      ]);
      final ajudar = g['AJUDAR']!;
      expect(ajudar.conjugation.map((c) => c.transformed),
          ['AJUDAR', 'EU PARA VOCÊ', 'VOCÊ PARA MIM']);
      expect(ajudar.desambiguation, ['AJUDAR&SOCORRER']);
    });

    test('groupByBase', () {
      final g = groupByBase(['CASA', 'CASA&LAR', 'BOLA&ESPORTE']);
      expect(g.first.base, 'CASA');
      expect(g.first.hasBase, isTrue);
      expect(g.last.hasBase, isFalse);
    });

    test('trie busca por prefixo', () {
      final t = SignTrie.parse(
          '{"root":{"children":{"C":{"children":{"A":{"children":{"S":{"children":{"A":{"children":{},"end":true}},"end":false}},"end":false}},"end":false}},"end":false}}');
      expect(t.searchSigns('ca'), ['CASA']);
      expect(t.searchSigns('X'), isEmpty);
      expect(SignTrie.parse('lixo').searchSigns(), isEmpty);
    });
  });

  group('reativo', () {
    test('Disposables libera em ordem inversa e so uma vez', () {
      final order = <int>[];
      final d = Disposables()
        ..add(() => order.add(1))
        ..add(() => order.add(2));
      d.dispose();
      d.dispose();
      expect(order, [2, 1]);
      d.add(() => order.add(3));
      expect(order, [2, 1, 3], reason: 'registro tardio libera na hora');
    });

    test('Signal notifica so com mudanca', () {
      final s = Signal(1);
      var n = 0;
      final unsub = s.listen(() => n++);
      s.value = 1;
      s.value = 2;
      unsub();
      s.value = 3;
      expect(n, 1);
    });
  });
}
