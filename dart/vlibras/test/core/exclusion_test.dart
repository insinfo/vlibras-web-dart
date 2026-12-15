@TestOn('vm')
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:vlibras/vlibras_core.dart';

import '../support/fake_transport.dart';

/// Elemento falso com suporte mínimo a seletores (`.classe`, `#id`, `tag`,
/// `[atributo]`).
class FakeEl implements ExclusionTarget {
  @override
  final String tagName;
  @override
  final String id;
  final Set<String> classes;
  final Set<String> attributes;
  @override
  final FakeEl? parent;

  FakeEl(this.tagName,
      {this.id = '',
      this.classes = const {},
      this.attributes = const {},
      this.parent});

  @override
  bool hasClass(String className) => classes.contains(className);

  @override
  bool matchesSelector(String selector) {
    if (selector.startsWith('.')) {
      return classes.contains(selector.substring(1));
    }
    if (selector.startsWith('#')) return id == selector.substring(1);
    if (selector.startsWith('[') && selector.endsWith(']')) {
      return attributes.contains(selector.substring(1, selector.length - 1));
    }
    return tagName == selector;
  }
}

void main() {
  group('ExclusionRules', () {
    final body = FakeEl('body');
    final main = FakeEl('main', parent: body);

    test('elemento comum passa', () {
      final p = FakeEl('p', parent: main);
      expect(ExclusionRules<FakeEl>(const VLibrasExclusion()).isExcluded(p),
          isFalse);
    });

    test('vlibras-ignore no proprio elemento exclui', () {
      final p = FakeEl('p', classes: {'vlibras-ignore'}, parent: main);
      expect(ExclusionRules<FakeEl>(const VLibrasExclusion()).isExcluded(p),
          isTrue);
    });

    test('vlibras-ignore em ancestral exclui os descendentes', () {
      final section =
          FakeEl('section', classes: {'vlibras-ignore'}, parent: main);
      final span = FakeEl('span', parent: FakeEl('p', parent: section));
      expect(ExclusionRules<FakeEl>(const VLibrasExclusion()).isExcluded(span),
          isTrue,
          reason: 'o original só olhava o próprio elemento');
    });

    test('seletor e classe configuraveis', () {
      final rules = ExclusionRules<FakeEl>(const VLibrasExclusion(
          selectors: ['[data-sigiloso]'], classes: {'dado-pessoal'}));
      final a = FakeEl('td',
          parent: FakeEl('tr', attributes: {'data-sigiloso'}, parent: main));
      final b = FakeEl('span', classes: {'dado-pessoal'}, parent: main);
      final c = FakeEl('span', parent: main);
      expect(rules.isExcluded(a), isTrue);
      expect(rules.isExcluded(b), isTrue);
      expect(rules.isExcluded(c), isFalse);
    });

    test('predicado e chamado no elemento e nos ancestrais', () {
      final visited = <String>[];
      final rules =
          ExclusionRules<FakeEl>(const VLibrasExclusion(), predicate: (el) {
        visited.add(el.tagName);
        return el.id == 'cpf';
      });
      final leaf = FakeEl('b', parent: FakeEl('div', id: 'cpf', parent: main));
      expect(rules.isExcluded(leaf), isTrue);
      expect(visited, ['b', 'div']);
    });

    test('predicado que lanca conta como exclusao', () {
      final rules = ExclusionRules<FakeEl>(const VLibrasExclusion(),
          predicate: (_) => throw StateError('falha'));
      expect(rules.isExcluded(FakeEl('p', parent: main)), isTrue);
    });

    test('nos do proprio widget sao excluidos', () {
      final rules = ExclusionRules<FakeEl>(const VLibrasExclusion(),
          widgetIds: {'vlibras-app-root'});
      final inside = FakeEl('button',
          parent: FakeEl('div', id: 'vlibras-app-root', parent: body));
      expect(rules.isExcluded(inside), isTrue);
    });

    test('tags ignoradas', () {
      final rules = ExclusionRules<FakeEl>(const VLibrasExclusion());
      expect(rules.isIgnoredTag('SCRIPT'), isTrue);
      expect(rules.isIgnoredTag('textarea'), isTrue);
      expect(rules.isIgnoredTag('p'), isFalse);
    });
  });

  group('TranslationGate', () {
    test('normaliza espacos', () async {
      final d =
          await const TranslationGate(null).check('  Olá,\n\n bom   dia ');
      expect((d as GateAllow).text, 'Olá, bom dia');
    });

    test('texto sem letra nem numero e bloqueado', () async {
      final d = await const TranslationGate(null).check(' --- ... ');
      expect((d as GateBlock).reason, TranslationBlockReason.invalidText);
    });

    test('gancho pode alterar o texto', () async {
      final gate = TranslationGate(
          (t) => t.replaceAll(RegExp(r'\d{3}\.\d{3}\.\d{3}-\d{2}'), 'CPF'));
      final d = await gate.check('meu cpf é 123.456.789-00') as GateAllow;
      expect(d.text, 'meu cpf é CPF');
    });

    test('gancho que devolve null cancela', () async {
      final d = await TranslationGate((_) => null).check('texto') as GateBlock;
      expect(d.reason, TranslationBlockReason.cancelledByHook);
    });

    test('gancho assincrono e gancho que lanca', () async {
      final ok = await TranslationGate((t) async => t.toUpperCase()).check('a');
      expect((ok as GateAllow).text, 'A');
      final bad = await TranslationGate((_) => throw Exception('x')).check('a');
      expect((bad as GateBlock).reason, TranslationBlockReason.cancelledByHook);
      expect(bad.error, isNotNull);
    });
  });

  group('TranslationService', () {
    late FakeTransport transport;
    late VLibrasEventHub hub;
    late List<VLibrasEvent> events;
    late List<UnityCommand> commands;

    TranslationService build({BeforeTranslate? hook}) {
      final config = VLibrasConfig(beforeTranslate: hook);
      final player = PlayerController(
          state: PlayerState(), config: config, send: commands.add);
      return TranslationService(
        gate: TranslationGate(hook),
        api:
            VLibrasApiClient(transport: transport, endpoints: config.endpoints),
        events: hub,
        widget: WidgetState(),
        player: player,
      );
    }

    setUp(() {
      transport = FakeTransport((_) => const HttpResponseData(200, 'GLOSA'));
      hub = VLibrasEventHub();
      events = [];
      hub.stream.listen(events.add);
      commands = [];
    });

    test('cancelamento pelo gancho nao gera requisicao', () async {
      final s = build(hook: (_) => null);
      await s.translateAndPlay('dado sigiloso 123',
          source: TranslationSource.textCapture);
      expect(transport.requests, isEmpty,
          reason: 'nada pode sair do navegador');
      expect(commands.where((c) => c.method == UnityMethods.play), isEmpty);
      expect(events.single, isA<VLibrasTranslationBlocked>());
    });

    test('texto alterado pelo gancho e o unico que sai', () async {
      final s = build(hook: (t) => t.replaceAll('Fulano', '***'));
      await s.translateAndPlay('Processo de Fulano');
      expect(jsonDecode(transport.requests.single.body!),
          {'text': 'Processo de ***'});
      expect(transport.bodies.join(), isNot(contains('Fulano')));
    });

    test('fluxo completo emite pedido e conclusao e toca a glosa', () async {
      final s = build();
      await s.translateAndPlay('Olá, bom dia');
      expect(events.map((e) => e.runtimeType), [
        VLibrasTranslationRequested,
        VLibrasTranslationCompleted,
      ]);
      expect(commands.last,
          const UnityCommand(UnityObjects.player, UnityMethods.play, 'GLOSA'));
      expect(s.player.state.isGlossTranslated.value, isTrue);
      expect(s.widget.isTranslating.value, isFalse);
    });

    test('falha do tradutor emite erro e soletra o texto autorizado', () async {
      transport.handler = (_) => const HttpResponseData(500, '');
      final s = build();
      await s.translateAndPlay('casa');
      expect(events.whereType<VLibrasError>().single.code,
          VLibrasErrorCode.translationError);
      expect(commands.last.params, 'casa');
    });

    test('widget desabilitado bloqueia antes do gancho', () async {
      var hookCalls = 0;
      final s = build(hook: (t) {
        hookCalls++;
        return t;
      });
      s.widget.enabled.value = false;
      await s.translate('texto');
      expect(hookCalls, 0);
      expect(transport.requests, isEmpty);
      expect((events.single as VLibrasTranslationBlocked).reason,
          TranslationBlockReason.disabled);
    });

    test('glosa pronta passa pelo gancho e nao chama o tradutor', () async {
      final s = build(hook: (t) => t);
      await s.playGloss('OLÁ');
      expect(transport.requests, isEmpty);
      expect(commands.last.params, 'OLÁ');
    });
  });
}
