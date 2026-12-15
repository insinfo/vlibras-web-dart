// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:convert';

import 'package:web/web.dart' as web;

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../core/dictionary.dart';
import '../../core/persistence.dart';
import '../../core/reactive.dart';
import '../../core/trie.dart';
import '../../core/widget_state.dart';
import '../app_context.dart';
import 'dom.dart';
import 'kit.dart';

/// Moldura comum das telas: cabeçalho com "voltar" e corpo rolável.
web.HTMLElement _screenFrame(AppContext ctx, Component owner,
    {required String title,
    required String iconName,
    required List<web.Node?> body,
    List<web.Node?> headerExtra = const []}) {
  final frame = h('div',
      attrs: {'role': 'region', 'aria-label': title},
      cls:
          'widget-radius absolute inset-0 z-9999 flex animate-move-up flex-col overflow-hidden bg-background',
      children: [
        h('div',
            cls:
                'flex items-center gap-2 border-b bg-primary px-2 py-1.5 text-primary-foreground',
            children: [
              button(
                  size: responsiveSize(ctx, 'icon', 'icon-sm'),
                  label: 'Voltar',
                  children: [icon(ctx, 'arrow-left')],
                  onClick: () => ctx.ui.screen.value = WidgetScreen.main),
              icon(ctx, iconName, cls: 'size-5'),
              h('h2', cls: 'mr-auto font-semibold text-sm', text: title),
              ...headerExtra,
            ]),
        h('div', cls: 'flex min-h-0 flex-1 flex-col', children: body),
      ]);
  listen<web.KeyboardEvent>(frame, 'keydown', (e) {
    if (e.key == 'Escape') {
      e.stopPropagation();
      ctx.ui.screen.value = WidgetScreen.main;
    }
  });
  owner.d.add(ctx.registry.frame(() => frame.focus()));
  frame.tabIndex = -1;
  return frame;
}

/// Tela "Sobre o VLibras" (`screens/about`).
class AboutScreen extends Component {
  AboutScreen(super.ctx);

  static const _partners = [
    (
      'ministerioGestao.webp',
      'Ministério da Gestão e da Inovação em Serviços Públicos'
    ),
    (
      'ministerioDireitosHumanos.webp',
      'Ministério dos Direitos Humanos e da Cidadania'
    ),
    ('lavid.webp', 'LAViD - UFPB'),
    ('rnp.webp', 'RNP'),
    ('camara-deputados.webp', 'Câmara dos Deputados'),
  ];

  @override
  web.HTMLElement build() => _screenFrame(ctx, this,
          title: 'Sobre o VLibras',
          iconName: 'info',
          body: [
            h('div',
                cls: 'flex flex-col gap-3 overflow-y-auto p-4 text-sm',
                children: [
                  h('p', children: [
                    txt('O '),
                    h('strong', text: 'VLibras'),
                    txt(' é uma suíte de ferramentas gratuitas e de código aberto que '
                        'traduz conteúdos digitais (texto, áudio e vídeo) do português '
                        'para a Língua Brasileira de Sinais (Libras).'),
                  ]),
                  h('p',
                      cls: 'text-muted-foreground text-xs',
                      text: 'Este widget é um port não oficial em Dart (pacote '
                          '"vlibras" v$vlibrasDartVersion), obra derivada do VLibras '
                          'Widget v$vlibrasUpstreamVersion, distribuída sob a LGPL-3.0. '
                          'O serviço de tradução e o avatar pertencem ao Governo Federal.'),
                  h('a',
                      cls: 'font-semibold text-primary underline',
                      attrs: {
                        'href':
                            'https://www.gov.br/governodigital/pt-br/acessibilidade-e-usuario/vlibras',
                        'target': '_blank',
                        'rel': 'noopener noreferrer',
                      },
                      text: 'Saiba mais em gov.br'),
                  h('div',
                      cls: 'grid grid-cols-2 items-center gap-3 pt-2',
                      children: [
                        for (final (file, alt) in _partners)
                          h('img',
                              cls: 'max-h-10 w-full object-contain',
                              attrs: {
                                'src': ctx.asset('images/$file'),
                                'alt': alt
                              }),
                      ]),
                ]),
          ]);
}

/// Tela "Dicionário" (`screens/dictionary`): busca na árvore de sinais,
/// categorias do repositório e histórico de recentes.
class DictionaryScreen extends Component {
  DictionaryScreen(super.ctx);

  static const _pageSize = 120;

  /// A árvore é baixada uma vez por instância do widget.
  static final _signsCache = Expando<Future<ApiResult<SignTrie>>>();
  static final _categoriesCache =
      Expando<Future<ApiResult<List<DictionaryCategory>>>>();

  final _query = Signal('');
  final _category = Signal<DictionaryCategory?>(null);
  final _words = Signal<List<String>?>(null);
  final _error = Signal<String?>(null);
  int _visible = _pageSize;
  SignTrie? _trie;

  @override
  web.HTMLElement build() {
    d.add(_query.dispose);
    d.add(_category.dispose);
    d.add(_words.dispose);
    d.add(_error.dispose);
    _loadHistory();

    final search = h('input',
        cls:
            'h-9 w-full rounded-lg border bg-background px-3 text-sm outline-primary placeholder:text-muted-foreground',
        attrs: {
          'type': 'search',
          'placeholder': 'Buscar sinal',
          'aria-label': 'Buscar sinal no dicionário',
          'autocomplete': 'off',
        }) as web.HTMLInputElement;
    Timer? debounce;
    listen(search, 'input', (_) {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 200), () {
        if (!isDisposed) _query.value = search.value.trim();
      });
    });
    d.add(() => debounce?.cancel());

    final chips = h('div', cls: 'flex gap-1 overflow-x-auto pb-1');
    final list = h('div',
        attrs: {'role': 'list'}, cls: 'flex-1 overflow-y-auto px-2 pb-2');
    final sentinel = h('div', cls: 'h-4');

    d.watch([_category, ctx.dictionaryHistory], () => _renderChips(chips));
    d.watch([_query, _words, _error, ctx.dictionaryHistory], () {
      _visible = _pageSize;
      _renderList(list, sentinel);
    });
    d.add(ctx.registry.intersectionObserver(sentinel, (visible) {
      if (!visible) return;
      _visible += _pageSize;
      _renderList(list, sentinel);
    }));

    unawaited(_loadSigns());
    unawaited(_loadCategories(chips));

    return _screenFrame(ctx, this,
        title: 'Dicionário',
        iconName: 'dictionary',
        body: [
          h('div', cls: 'flex flex-col gap-2 p-2', children: [search, chips]),
          list,
        ]);
  }

  Future<void> _loadSigns() async {
    final future = _signsCache[ctx] ??= ctx.api.fetchSigns();
    final result = await future;
    if (isDisposed) return;
    switch (result) {
      case ApiSuccess(:final data):
        _trie = data;
        _words.value = data.searchSigns();
      case ApiFailure(:final code):
        _signsCache[ctx] = null;
        _error.value = code.message;
    }
  }

  List<DictionaryCategory> _categories = const [];

  Future<void> _loadCategories(web.HTMLElement chips) async {
    final future = _categoriesCache[ctx] ??= ctx.api.fetchCategories();
    final result = await future;
    if (isDisposed) return;
    if (result case ApiSuccess(:final data)) {
      _categories = data.where((c) => c.active).toList();
      _renderChips(chips);
    } else {
      _categoriesCache[ctx] = null;
    }
  }

  Future<void> _selectCategory(DictionaryCategory? category) async {
    _category.value = category;
    if (category == null) {
      _words.value = _trie?.searchSigns();
      return;
    }
    _words.value = null;
    final result = await ctx.api.fetchCategorySigns(category.name);
    if (isDisposed || _category.value != category) return;
    switch (result) {
      case ApiSuccess(:final data):
        _words.value = data;
      case ApiFailure(:final code):
        _error.value = code.message;
    }
  }

  void _renderChips(web.HTMLElement chips) {
    web.HTMLElement chip(String label, bool active, void Function() onClick,
            {String? iconName}) =>
        button(
            variant: active ? 'default' : 'outline',
            size: 'xs',
            cls: 'shrink-0 rounded-full',
            attrs: {'aria-pressed': '$active'},
            children: [
              if (iconName != null) icon(ctx, iconName, cls: 'size-3.5'),
              txt(label),
            ],
            onClick: onClick);
    final current = _category.value;
    setChildren(chips, [
      chip('Todos', current == null, () => _selectCategory(null),
          iconName: 'categories/all'),
      for (final c in _categories)
        chip(c.name, current?.id == c.id, () => _selectCategory(c),
            iconName: categoryIcons[c.id]),
    ]);
  }

  void _renderList(web.HTMLElement list, web.HTMLElement sentinel) {
    final error = _error.value;
    final words = _words.value;
    if (error != null) {
      setChildren(list, [
        h('p',
            attrs: {'role': 'alert'},
            cls: 'p-4 text-center text-sm',
            text: error),
      ]);
      return;
    }
    if (words == null) {
      setChildren(list, [
        h('div', cls: 'flex justify-center p-6', children: [spinner()]),
      ]);
      return;
    }
    final query = _query.value.toUpperCase();
    final filtered = query.isEmpty
        ? words
        : (_category.value == null && _trie != null
            ? _trie!.searchSigns(query)
            : words.where((w) => w.toUpperCase().startsWith(query)).toList());
    final history = ctx.dictionaryHistory.value;
    final nodes = <web.Node?>[];
    if (query.isEmpty && _category.value == null && history.isNotEmpty) {
      nodes
        ..add(_heading('Recentes'))
        ..addAll(history.map(_item));
    }
    if (filtered.isEmpty) {
      nodes.add(h('p',
          cls: 'p-4 text-center text-muted-foreground text-sm',
          text: 'Nenhum sinal encontrado.'));
    }
    var count = 0;
    for (final group in groupByAlphabet(filtered)) {
      if (count >= _visible) break;
      nodes.add(_heading(group.letter));
      for (final word in group.items) {
        if (count++ >= _visible) break;
        nodes.add(_item(word));
      }
    }
    if (count >= _visible) nodes.add(sentinel);
    setChildren(list, nodes);
  }

  web.HTMLElement _heading(String label) => h('h3',
      cls:
          'sticky top-0 z-1 bg-background px-2 pt-2 pb-1 font-bold text-primary text-xs',
      text: label);

  web.HTMLElement _item(String word) => h('div', attrs: {
        'role': 'listitem'
      }, children: [
        button(
            variant: 'ghost',
            size: 'sm',
            cls: 'w-full justify-start font-medium',
            children: [
              h('span', cls: 'truncate', text: _label(word)),
            ],
            onClick: () => _play(word)),
      ]);

  /// `CASA&LAR` vira `CASA (LAR)`, como a desambiguação do original.
  static String _label(String word) {
    final parts = word.split('&');
    return parts.length == 1
        ? word
        : '${parts.first} (${parts.skip(1).join(', ')})';
  }

  void _play(String word) {
    final history = [
      word,
      ...ctx.dictionaryHistory.value.where((w) => w != word)
    ].take(10).toList();
    ctx.dictionaryHistory.value = history;
    ctx.prefs.writeRaw(PersistedKey.dictionaryHistory, jsonEncode(history));
    ctx.ui.screen.value = WidgetScreen.main;
    ctx.ui.callback.value = CallbackAction(
        () => ctx.ui.screen.value = WidgetScreen.dictionary,
        label: 'Voltar ao Dicionário',
        icon: 'dictionary');
    ctx.widget.text.value = null;
    ctx.playerState.isGlossTranslated.value = false;
    ctx.player.play(word);
  }

  void _loadHistory() {
    if (ctx.dictionaryHistory.value.isNotEmpty) return;
    final raw = ctx.prefs.readRaw(PersistedKey.dictionaryHistory);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        ctx.dictionaryHistory.value =
            decoded.whereType<String>().take(10).toList();
      }
    } catch (_) {}
  }
}
