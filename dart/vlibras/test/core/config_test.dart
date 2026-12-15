@TestOn('vm')
library;

import 'package:test/test.dart';
import 'package:vlibras/vlibras_core.dart';

void main() {
  group('VLibrasConfig', () {
    test('padroes equivalem ao original exceto analytics', () {
      final c = VLibrasConfig();
      expect(c.assetsUrl.toString(), 'https://vlibras.gov.br/app/');
      expect(c.resolvedPlayerUrl.toString(),
          'https://vlibras.gov.br/app/unity/index.html');
      expect(c.endpoints.translate.toString(),
          'https://traducao2.vlibras.gov.br/translate');
      expect(c.position, VLibrasPosition.right);
      expect(c.showButton, isTrue);
      expect(c.analytics.enabled, isFalse,
          reason: 'analytics só com opt-in explícito');
      expect(c.persistence.enabled, isTrue);
      expect(c.persistence.keyFor(PersistedKey.widget), '@vlibras-widget');
      expect(c.persistence.keyFor(PersistedKey.player), '@vlibras/player');
    });

    test('assetsUrl ganha barra final e resolve assets e player', () {
      final c = VLibrasConfig(assetsUrl: Uri.parse('/static/vlibras'));
      expect(c.assetsUrl.toString(), '/static/vlibras/');
      expect(c.asset('icons/x.webp').toString(),
          '/static/vlibras/assets/icons/x.webp');
      expect(c.asset('/images/flags/BR.webp').toString(),
          '/static/vlibras/assets/images/flags/BR.webp');
      expect(
          c.resolvedPlayerUrl.toString(), '/static/vlibras/unity/index.html');
    });

    test('playerUrl explicito prevalece', () {
      final c = VLibrasConfig(
          assetsUrl: Uri.parse('/a/'),
          playerUrl: Uri.parse('https://cdn.example/unity/index.html'));
      expect(c.resolvedPlayerUrl.host, 'cdn.example');
    });

    test('timeout precisa ser positivo', () {
      expect(() => VLibrasConfig(requestTimeout: Duration.zero),
          throwsArgumentError);
    });

    test('copyWith troca so o que foi pedido', () {
      final c = VLibrasConfig(position: VLibrasPosition.left);
      final d = c.copyWith(showButton: false);
      expect(d.position, VLibrasPosition.left);
      expect(d.showButton, isFalse);
      expect(d.assetsUrl, c.assetsUrl);
    });

    test('posicao aceita o formato do loader', () {
      expect(VLibrasPosition.parse('l'), VLibrasPosition.left);
      expect(VLibrasPosition.parse('L'), VLibrasPosition.left);
      expect(VLibrasPosition.parse('r'), VLibrasPosition.right);
      expect(VLibrasPosition.parse(null), VLibrasPosition.right);
    });

    test('avatar desconhecido vira null', () {
      expect(VLibrasAvatar.tryParse('guga'), VLibrasAvatar.guga);
      expect(VLibrasAvatar.tryParse('random'), isNull);
    });
  });

  group('VLibrasEndpoints', () {
    test('urls por regiao terminam com barra', () {
      final e = VLibrasEndpoints.production
          .copyWith(dictionary: Uri.parse('https://meu.servidor/dic'));
      expect(e.dictionaryForRegion('SP').toString(),
          'https://meu.servidor/dic/SP/');
      expect(e.dictionaryStaticForRegion('BR').toString(),
          'https://dicionario2.vlibras.gov.br/static/BUNDLES/2018.3.1/WEBGL/BR/');
    });

    test('wiktionary pode ser desligado', () {
      final e = VLibrasEndpoints.production.copyWith(disableWiktionary: true);
      expect(e.wiktionary, isNull);
      expect(VLibrasEndpoints.production.wiktionary, isNotNull);
    });
  });

  group('VLibrasAnalytics', () {
    test('desligado por padrao', () {
      const a = VLibrasAnalytics.disabled();
      expect(a.enabled, isFalse);
      expect(a.host.host, 'us.i.posthog.com');
    });

    test('opt-in exige token', () {
      expect(VLibrasAnalytics.postHog(projectToken: ' ').enabled, isFalse);
      final a = VLibrasAnalytics.postHog(
          projectToken: 'phc_x',
          samplingRate: 3,
          host: Uri.parse('https://ph.local'));
      expect(a.enabled, isTrue);
      expect(a.samplingRate, 1.0);
      expect(a.host.host, 'ph.local');
      expect(a.requireConsent, isTrue);
    });
  });
}
