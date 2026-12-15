// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

import 'persistence.dart';

/// Lado da tela em que o botão de acesso e o painel aparecem.
enum VLibrasPosition {
  left,
  right;

  /// Aceita os valores do loader original (`"l"`/`"r"`) e os nomes completos.
  static VLibrasPosition parse(String? value) {
    final v = value?.trim().toLowerCase();
    return (v == 'l' || v == 'left') ? left : right;
  }
}

/// Avatares 3D disponíveis no player Unity.
enum VLibrasAvatar {
  icaro,
  hosana,
  guga;

  /// Nome usado pelo player Unity (`PlayerManager.Change`).
  String get id => name;

  /// Interpreta o nome do avatar; devolve `null` para valores desconhecidos.
  static VLibrasAvatar? tryParse(String? value) {
    for (final a in values) {
      if (a.name == value?.trim().toLowerCase()) return a;
    }
    return null;
  }
}

/// Gancho chamado imediatamente antes de qualquer texto sair do navegador.
///
/// Recebe o texto já normalizado. Devolver `null` (ou texto vazio) cancela o
/// envio; devolver outro texto substitui o que será enviado ao tradutor.
typedef BeforeTranslate = FutureOr<String?> Function(String text);

/// Endereços dos serviços remotos usados pelo widget.
///
/// Os padrões correspondem a `src/core/config/index.ts` do original. Todos
/// podem ser trocados para servidores próprios (self-host).
class VLibrasEndpoints {
  /// `POST {"text": "..."}` → glosa em texto puro ou JSON `{"traducao": ...}`.
  final Uri translate;

  /// URL-base dos pacotes de sinais carregados pelo player Unity
  /// (`setBaseUrl`). Recebe o sufixo da região (`BR/`, `SP/` ...).
  final Uri dictionary;

  /// URL-base dos sinais estáticos (glosas fixas da interface).
  final Uri dictionaryStatic;

  /// API do repositório com as categorias do dicionário (`/tags`, `/tagsigns`).
  final Uri dictionaryCategories;

  /// Árvore de prefixos (trie) com todos os sinais do dicionário.
  final Uri signs;

  /// `POST` da avaliação de tradução (feedback).
  final Uri review;

  /// API do Wiktionary para o significado das palavras do dicionário.
  /// `null` desliga a consulta (nenhuma palavra é enviada ao Wiktionary).
  final Uri? wiktionary;

  const VLibrasEndpoints({
    required this.translate,
    required this.dictionary,
    required this.dictionaryStatic,
    required this.dictionaryCategories,
    required this.signs,
    required this.review,
    this.wiktionary,
  });

  /// Endereços de produção do VLibras.
  static final VLibrasEndpoints production = VLibrasEndpoints(
    translate: Uri.parse('https://traducao2.vlibras.gov.br/translate'),
    dictionary: Uri.parse('https://dicionario2.vlibras.gov.br/2018.3.1/WEBGL/'),
    dictionaryStatic: Uri.parse(
        'https://dicionario2.vlibras.gov.br/static/BUNDLES/2018.3.1/WEBGL/'),
    dictionaryCategories: Uri.parse('https://repositorio.vlibras.gov.br/api'),
    signs: Uri.parse(
        'https://dicionario2.vlibras.gov.br/static/TREES/2018.3.1.json'),
    review: Uri.parse('https://traducao2.vlibras.gov.br/review'),
    wiktionary: Uri.parse('https://pt.wiktionary.org/'),
  );

  /// Endereços de homologação (`dth`) do VLibras.
  static final VLibrasEndpoints homolog = VLibrasEndpoints(
    translate: Uri.parse('https://traducao2-dth.vlibras.gov.br/translate'),
    dictionary:
        Uri.parse('https://dicionario2-dth.vlibras.gov.br/2018.3.1/WEBGL/'),
    dictionaryStatic: Uri.parse(
        'https://dicionario2-dth.vlibras.gov.br/static/BUNDLES/2018.3.1/WEBGL/'),
    dictionaryCategories:
        Uri.parse('https://repositorio-dth.vlibras.gov.br/api'),
    signs: Uri.parse(
        'https://dicionario2-dth.vlibras.gov.br/signs?version=2018.3.1'),
    review: Uri.parse('https://traducao2-dth.vlibras.gov.br/review'),
    wiktionary: Uri.parse('https://pt.wiktionary.org/'),
  );

  VLibrasEndpoints copyWith({
    Uri? translate,
    Uri? dictionary,
    Uri? dictionaryStatic,
    Uri? dictionaryCategories,
    Uri? signs,
    Uri? review,
    Uri? wiktionary,
    bool disableWiktionary = false,
  }) {
    return VLibrasEndpoints(
      translate: translate ?? this.translate,
      dictionary: dictionary ?? this.dictionary,
      dictionaryStatic: dictionaryStatic ?? this.dictionaryStatic,
      dictionaryCategories: dictionaryCategories ?? this.dictionaryCategories,
      signs: signs ?? this.signs,
      review: review ?? this.review,
      wiktionary: disableWiktionary ? null : (wiktionary ?? this.wiktionary),
    );
  }

  /// URL dos pacotes de sinais de uma região (sempre terminada em `/`).
  Uri dictionaryForRegion(String abbreviation) =>
      ensureTrailingSlash(dictionary).resolve('$abbreviation/');

  /// URL dos sinais estáticos de uma região (sempre terminada em `/`).
  Uri dictionaryStaticForRegion(String abbreviation) =>
      ensureTrailingSlash(dictionaryStatic).resolve('$abbreviation/');
}

/// Configuração do analytics (PostHog). Desligado por padrão.
class VLibrasAnalytics {
  /// `true` só quando houver opt-in explícito com [VLibrasAnalytics.postHog].
  final bool enabled;

  /// Token público do projeto no PostHog.
  final String? projectToken;

  final Uri? _host;

  /// Host da API do PostHog.
  Uri get host => _host ?? Uri.parse('https://us.i.posthog.com');

  /// Fração dos carregamentos que gera o evento `widget_initialized`.
  final double samplingRate;

  /// Quando `true` (padrão), o widget mostra o banner de consentimento e só
  /// envia eventos depois de o usuário aceitar.
  final bool requireConsent;

  const VLibrasAnalytics._({
    required this.enabled,
    required this.projectToken,
    required Uri? host,
    required this.samplingRate,
    required this.requireConsent,
  }) : _host = host;

  /// Nenhum evento é coletado e o banner de consentimento não aparece.
  const VLibrasAnalytics.disabled()
      : this._(
          enabled: false,
          projectToken: null,
          host: null,
          samplingRate: 0,
          requireConsent: true,
        );

  /// Opt-in explícito no PostHog.
  VLibrasAnalytics.postHog({
    required String projectToken,
    Uri? host,
    double samplingRate = 0.07,
    bool requireConsent = true,
  }) : this._(
          enabled: projectToken.trim().isNotEmpty,
          projectToken: projectToken.trim(),
          host: host,
          samplingRate: samplingRate.clamp(0, 1).toDouble(),
          requireConsent: requireConsent,
        );
}

/// Regras de exclusão de conteúdo configuráveis por seletor e classe CSS.
///
/// A classe `vlibras-ignore` do original vale sempre. Um elemento é excluído
/// quando ele **ou qualquer ancestral** casa com uma das regras; o texto de
/// um elemento excluído nunca é enviado ao tradutor nem ao player.
class VLibrasExclusion {
  /// Classe herdada do original (`src/core/dom/index.ts`).
  static const ignoreClass = 'vlibras-ignore';

  /// Tags cujo conteúdo nunca é lido como texto.
  static const defaultIgnoredTags = <String>{
    'html',
    'head',
    'script',
    'style',
    'noscript',
    'template',
    'iframe',
    'meta',
    'canvas',
    'textarea',
    'object',
    'embed',
  };

  /// Seletores CSS adicionais (ex.: `[data-sigiloso]`, `.cpf`).
  final List<String> selectors;

  /// Classes adicionais além de `vlibras-ignore`.
  final Set<String> classes;

  /// Tags cujo conteúdo é ignorado na extração de texto.
  final Set<String> ignoredTags;

  /// Ignora elementos invisíveis (`display: none`, `visibility: hidden`,
  /// atributo `hidden`) ao montar o texto, como faz o `innerText`.
  final bool skipHidden;

  const VLibrasExclusion({
    this.selectors = const [],
    this.classes = const {},
    this.ignoredTags = defaultIgnoredTags,
    this.skipHidden = true,
  });

  /// Todas as classes que excluem conteúdo, incluindo `vlibras-ignore`.
  Set<String> get allClasses => {ignoreClass, ...classes};
}

/// Configuração completa do widget, passada como objeto Dart.
class VLibrasConfig {
  /// Raiz onde estão `assets/` e `unity/` (equivale ao `rootPath` do loader).
  final Uri assetsUrl;

  /// Página do player Unity carregada no iframe. Padrão:
  /// `{assetsUrl}/unity/index.html`.
  final Uri? playerUrl;

  /// Serviços remotos.
  final VLibrasEndpoints endpoints;

  /// Avatar inicial; `null` mantém o último escolhido (ou Ícaro).
  final VLibrasAvatar? avatar;

  /// Sorteia o avatar a cada carregamento (o `"random"` do original).
  final bool randomAvatar;

  /// Lado da tela.
  final VLibrasPosition position;

  /// Mostra o botão flutuante de acesso.
  final bool showButton;

  /// URL de personalização repassada ao player (`CustomizationBridge.setURL`).
  final String? personalizationUrl;

  /// Tempo máximo de cada requisição HTTP.
  final Duration requestTimeout;

  /// Persistência das preferências.
  final VLibrasPersistence persistence;

  /// Analytics (desligado por padrão).
  final VLibrasAnalytics analytics;

  /// Exclusão de conteúdo por classe e seletor.
  final VLibrasExclusion exclusion;

  /// Gancho chamado antes de qualquer envio de texto.
  final BeforeTranslate? beforeTranslate;

  /// Liga a captura de texto por clique na página enquanto o painel está
  /// aberto. Desligada, o widget só traduz pelo Tradutor ou pela API Dart.
  final bool textCapture;

  /// Reproduz a animação de boas-vindas quando o player termina de carregar.
  final bool playWelcome;

  /// Depois de quanto tempo fechado o player é desmontado (libera memória).
  final Duration idleTeardown;

  /// Versão usada para invalidar o cache dos assets (`?v=`).
  final String assetsVersion;

  VLibrasConfig({
    Uri? assetsUrl,
    this.playerUrl,
    VLibrasEndpoints? endpoints,
    this.avatar,
    this.randomAvatar = false,
    this.position = VLibrasPosition.right,
    this.showButton = true,
    this.personalizationUrl,
    this.requestTimeout = const Duration(seconds: 10),
    this.persistence = const VLibrasPersistence.localStorage(),
    this.analytics = const VLibrasAnalytics.disabled(),
    this.exclusion = const VLibrasExclusion(),
    this.beforeTranslate,
    this.textCapture = true,
    this.playWelcome = true,
    this.idleTeardown = const Duration(minutes: 5),
    this.assetsVersion = vlibrasUpstreamVersion,
  })  : assetsUrl = ensureTrailingSlash(
            assetsUrl ?? Uri.parse('https://vlibras.gov.br/app/')),
        endpoints = endpoints ?? VLibrasEndpoints.production {
    if (requestTimeout <= Duration.zero) {
      throw ArgumentError.value(
          requestTimeout, 'requestTimeout', 'deve ser positivo');
    }
  }

  /// Página do player efetivamente usada.
  Uri get resolvedPlayerUrl =>
      playerUrl ?? assetsUrl.resolve('unity/index.html');

  /// URL absoluta (ou relativa à página) de um asset em `assets/`.
  Uri asset(String relativePath) {
    final clean = relativePath.replaceFirst(RegExp(r'^/+'), '');
    return assetsUrl.resolve('assets/$clean');
  }

  VLibrasConfig copyWith({
    Uri? assetsUrl,
    Uri? playerUrl,
    VLibrasEndpoints? endpoints,
    VLibrasAvatar? avatar,
    bool? randomAvatar,
    VLibrasPosition? position,
    bool? showButton,
    String? personalizationUrl,
    Duration? requestTimeout,
    VLibrasPersistence? persistence,
    VLibrasAnalytics? analytics,
    VLibrasExclusion? exclusion,
    BeforeTranslate? beforeTranslate,
    bool? textCapture,
    bool? playWelcome,
    Duration? idleTeardown,
    String? assetsVersion,
  }) {
    return VLibrasConfig(
      assetsUrl: assetsUrl ?? this.assetsUrl,
      playerUrl: playerUrl ?? this.playerUrl,
      endpoints: endpoints ?? this.endpoints,
      avatar: avatar ?? this.avatar,
      randomAvatar: randomAvatar ?? this.randomAvatar,
      position: position ?? this.position,
      showButton: showButton ?? this.showButton,
      personalizationUrl: personalizationUrl ?? this.personalizationUrl,
      requestTimeout: requestTimeout ?? this.requestTimeout,
      persistence: persistence ?? this.persistence,
      analytics: analytics ?? this.analytics,
      exclusion: exclusion ?? this.exclusion,
      beforeTranslate: beforeTranslate ?? this.beforeTranslate,
      textCapture: textCapture ?? this.textCapture,
      playWelcome: playWelcome ?? this.playWelcome,
      idleTeardown: idleTeardown ?? this.idleTeardown,
      assetsVersion: assetsVersion ?? this.assetsVersion,
    );
  }
}

/// Versão do VLibras Web Browsers da qual este port deriva.
const vlibrasUpstreamVersion = '7.12.3';

/// Versão deste pacote Dart.
const vlibrasDartVersion = '0.1.0';

/// Garante a barra final, para que `resolve` trate a URL como diretório.
Uri ensureTrailingSlash(Uri uri) {
  if (uri.path.endsWith('/')) return uri;
  return uri.replace(path: '${uri.path}/');
}
