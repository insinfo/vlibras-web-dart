// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../core/player/player_controller.dart';
import '../../core/reactive.dart';
import '../app_context.dart';
import 'dom.dart';

/// Base dos componentes: constrói o elemento uma vez e libera tudo em
/// [dispose] (inscrições, filhos e o próprio nó).
abstract class Component {
  final AppContext ctx;
  final Disposables d = Disposables();
  final List<Component> _children = [];
  web.HTMLElement? _element;

  Component(this.ctx);

  web.HTMLElement get element => _element ??= build();

  web.HTMLElement build();

  /// Registra um subcomponente para ser liberado junto.
  T child<T extends Component>(T component) {
    _children.add(component);
    return component;
  }

  bool get isDisposed => d.isDisposed;

  void dispose() {
    if (d.isDisposed) return;
    for (final c in _children.reversed) {
      c.dispose();
    }
    _children.clear();
    d.dispose();
    _element?.remove();
  }
}

/// Área cujo conteúdo é refeito inteiro a cada mudança, liberando os
/// componentes da renderização anterior.
class Outlet {
  final web.HTMLElement element;
  final List<Component> _components = [];

  Outlet(this.element);

  void render(List<Object?> items) {
    clear();
    for (final item in items) {
      if (item is Component) {
        _components.add(item);
        element.append(item.element);
      } else if (item != null) {
        element.append(item as web.Node);
      }
    }
  }

  void clear() {
    for (final c in _components) {
      c.dispose();
    }
    _components.clear();
    setChildren(element, const []);
  }
}

/// `addEventListener` num nó do próprio widget. Esses listeners morrem com
/// o nó; os do documento e da janela passam pelo `ListenerRegistry`.
void listen<T extends web.Event>(
    web.EventTarget target, String type, void Function(T event) handler) {
  target.addEventListener(type, ((web.Event e) => handler(e as T)).toJS);
}

/// Ícone `webp` tingido com a cor do texto (`ui/icon.tsx`).
web.HTMLElement icon(AppContext ctx, String name,
    {String? cls, bool colored = false}) {
  final img =
      h('img', cls: 'block size-full object-contain object-center', attrs: {
    'alt': '',
    'draggable': 'false',
    'decoding': 'sync',
    'src': ctx.asset('icons/$name.webp'),
  });
  if (!colored) {
    img.style
      ..setProperty('filter', 'drop-shadow(0 256px 0 currentColor)')
      ..setProperty('transform', 'translateY(-256px) translateZ(0)');
  }
  return h('i',
      cls: cn(
          ['inline-block shrink-0', colored ? null : 'overflow-hidden', cls]),
      attrs: {'aria-hidden': 'true'},
      children: [img]);
}

const _buttonBase =
    "flex cursor-pointer items-center justify-center [&>svg]:shrink-0 [&>i:not([class*='size-'])]:size-5.25 gap-x-2 rounded-lg text-foreground";

const buttonVariants = <String, String>{
  'default':
      'bg-primary text-primary-foreground outline-primary-foreground hover:brightness-115',
  'outline': 'border border-foreground/20 hover:bg-foreground/5',
  'ghost': 'bg-transparent hover:bg-muted',
  'muted': 'bg-muted text-foreground hover:bg-accent',
  'secondary': 'bg-secondary text-secondary-foreground hover:brightness-110',
  'destructive':
      'bg-destructive text-destructive-foreground outline-destructive-foreground hover:brightness-125',
  'outline-gov':
      'border border-primary hover:bg-primary/15 text-primary active:bg-primary/20',
  'muted-gov': 'bg-primary/15 text-primary hover:bg-primary/20',
  'ghost-gov':
      'bg-primary/10 text-primary hover:bg-primary/15 active:bg-primary/20',
};

const buttonSizes = <String, String>{
  'default': 'h-9 px-3.5 py-2',
  'xl': 'h-12 px-4.5 py-2',
  'lg': 'h-10 px-4 py-1.25',
  'sm': "h-8 gap-1.5 px-3 py-1.25 text-sm [&>i:not([class*='size-'])]:size-5",
  'xs': "h-7 gap-1 px-2.5 py-1 text-xs [&>i:not([class*='size-'])]:size-4",
  'icon': "size-9 shrink-0 [&>i:not([class*='size-'])]:size-5.25",
  'icon-xl': "size-12 shrink-0 [&>i:not([class*='size-'])]:size-6.5",
  'icon-lg': "size-10 shrink-0 [&>i:not([class*='size-'])]:size-6",
  'icon-sm': "size-8 shrink-0 text-sm [&>i:not([class*='size-'])]:size-4.5",
  'icon-xs': "size-7 shrink-0 [&>i:not([class*='size-'])]:size-4",
};

/// Classes de um botão (`buttonVariants`).
String buttonClass(
        {String variant = 'default', String size = 'default', String? cls}) =>
    cn([_buttonBase, buttonVariants[variant], buttonSizes[size], cls]);

/// Botão no padrão do widget (`ui/button.tsx`).
web.HTMLButtonElement button({
  String variant = 'default',
  String size = 'default',
  String? cls,
  String? label,
  String? id,
  List<web.Node?> children = const [],
  void Function()? onClick,
  Map<String, String>? attrs,
}) {
  final b = h('button',
      id: id,
      cls: buttonClass(variant: variant, size: size, cls: cls),
      attrs: {
        'type': 'button',
        if (label != null) 'aria-label': label,
        ...?attrs,
      },
      children: children) as web.HTMLButtonElement;
  if (onClick != null) listen<web.MouseEvent>(b, 'click', (_) => onClick());
  return b;
}

/// Habilita ou desabilita um botão como o original (inert + opacidade).
void setButtonDisabled(web.HTMLButtonElement b, bool disabled) {
  b.disabled = disabled;
  setInert(b, disabled);
  b.tabIndex = disabled ? -1 : 0;
  toggleClass(b, 'opacity-50', disabled);
}

/// Spinner (`ui/spinner.tsx`).
web.HTMLElement spinner({String? cls, int size = 24}) => h('span',
        cls:
            cn(['flex shrink-0 items-center justify-center text-primary', cls]),
        children: [
          svg('<svg aria-hidden="true" xmlns="http://www.w3.org/2000/svg" '
              'width="$size" height="$size" viewBox="0 0 24 24" fill="none" '
              'stroke="currentColor" stroke-width="2.5" stroke-linecap="round" '
              'stroke-linejoin="round" class="animate-spin">'
              '<path d="M21 12a9 9 0 1 1-6.219-8.56" /></svg>'),
          h('span', cls: 'sr-only', text: 'Carregando...'),
        ]);

/// Tamanho de botão que acompanha o modo celular.
String responsiveSize(AppContext ctx, String desktop, String mobile) =>
    ctx.isMobile.value ? mobile : desktop;

/// Tooltip visual (`ui/tooltip.tsx`, sempre `visualOnly`): aparece no
/// hover/foco e some em dispositivos de toque.
class Tooltip extends Component {
  final web.HTMLElement trigger;
  final String Function() content;
  final List<Listenable> deps;
  final String placement;
  final String align;
  final String? arrow;
  final int offset;
  final String? cls;
  final bool Function()? disabled;

  web.HTMLElement? _tip;

  Tooltip(
    super.ctx, {
    required this.trigger,
    required this.content,
    this.deps = const [],
    this.placement = 'top',
    this.align = 'center',
    this.arrow,
    this.offset = -4,
    this.cls,
    this.disabled,
  });

  static final bool _isTouch = () {
    try {
      return web.window.matchMedia('(hover: none)').matches;
    } catch (_) {
      return false;
    }
  }();

  @override
  web.HTMLElement build() {
    final wrapper = h('div',
        cls:
            'relative inline-block has-[>[role=button][aria-disabled=true]]:pointer-events-none has-[>button:disabled]:pointer-events-none',
        children: [trigger]);
    listen(wrapper, 'mouseenter', (_) => _show(wrapper));
    listen(wrapper, 'mouseleave', (_) => _hide());
    listen(wrapper, 'focusin', (_) => _show(wrapper));
    listen(wrapper, 'focusout', (_) => _hide());
    listen<web.KeyboardEvent>(wrapper, 'keydown', (e) {
      if (e.key != 'Escape' || _tip == null) return;
      e.stopPropagation();
      _hide();
    });
    for (final dep in deps) {
      d.add(dep.listen(() {
        final tip = _tip;
        if (tip != null) _fill(tip);
      }));
    }
    return wrapper;
  }

  void _show(web.HTMLElement wrapper) {
    if (_isTouch || (disabled?.call() ?? false) || _tip != null) return;
    if (content().isEmpty) return;
    final tip = h('div',
        attrs: {
          'data-slot': 'tooltip-content',
          'role': 'tooltip',
          'aria-hidden': 'true'
        },
        cls: cn([
          'border bg-popover bg-background backdrop-blur-sm **:text-foreground',
          'absolute z-99999 rounded-lg px-3 py-1.5 expanded:text-sm text-popover-foreground text-xs shadow-lg transition-opacity duration-200',
          if (placement == 'bottom')
            '-bottom-4 left-1/2 -translate-x-1/2 translate-y-full animate-move-down',
          if (placement == 'top')
            '-top-4 left-1/2 -translate-x-1/2 -translate-y-full animate-move-up',
          if (align == 'start') 'right-auto! left-0! translate-x-0',
          if (align == 'end') 'right-0! left-auto! translate-x-0',
          cls,
        ]));
    if (placement == 'top') tip.style.marginTop = '${-offset}px';
    if (placement == 'bottom') tip.style.marginBottom = '${-offset}px';
    _fill(tip);
    _tip = tip;
    wrapper.append(tip);
  }

  void _fill(web.HTMLElement tip) {
    final a = arrow;
    setChildren(tip, [
      h('div', cls: 'relative font-semibold', children: [
        txt(content()),
        if (a != null)
          h('div',
              attrs: {'data-slot': 'arrow-container'},
              cls: cn([
                'absolute left-1/2 -ml-2 flex max-h-2 items-center justify-center overflow-hidden',
                if (a.contains('top')) '-top-3.5',
                if (a.contains('bottom')) '-bottom-3.5',
                if (a.contains('left')) 'left-2',
                if (a.contains('right')) '-right-1 left-auto',
              ]),
              children: [
                h('span',
                    attrs: {'data-slot': 'arrow'},
                    cls: cn([
                      '-z-50 h-4 w-4 rotate-45 border bg-popover bg-background backdrop-blur-sm',
                      a.contains('top') ? 'mt-3.5' : 'mb-3.5',
                    ])),
              ]),
      ]),
    ]);
  }

  void _hide() {
    _tip?.remove();
    _tip = null;
  }
}

int _dropdownSeq = 0;

/// Menu suspenso com navegação por teclado (`ui/dropdown.tsx`), sobre o
/// `dropdown` do daisyUI. Só um aberto por vez (`UiState.openDropdown`).
class Dropdown extends Component {
  final String cls;
  final web.HTMLButtonElement triggerButton;
  final web.Node triggerNode;
  final web.HTMLElement content;
  final bool showOverlay;

  /// Força aberto/fechado (o guia rápido usa); `null` deixa o usuário mandar.
  final bool? Function()? forcedOpen;

  final String id = 'dd${_dropdownSeq++}';

  Dropdown(
    super.ctx, {
    required this.cls,
    required this.triggerButton,
    web.Node? triggerNode,
    required this.content,
    this.showOverlay = true,
    this.forcedOpen,
  }) : triggerNode = triggerNode ?? triggerButton;

  static const _itemSelector = '[role^="menuitem"]';

  bool get isOpen => forcedOpen?.call() ?? ctx.ui.openDropdown.value == id;

  void setOpen(bool open) {
    if (open) {
      ctx.ui.openDropdown.value = id;
    } else if (ctx.ui.openDropdown.value == id) {
      ctx.ui.openDropdown.value = null;
      triggerButton.focus();
    }
  }

  List<web.HTMLElement> _items() {
    final list = content.querySelectorAll(_itemSelector);
    return [
      for (var i = 0; i < list.length; i++)
        if ((list.item(i)! as web.Element).closest('[inert]') == null)
          list.item(i)! as web.HTMLElement,
    ];
  }

  void _roving([web.Element? active]) {
    final items = _items();
    if (items.isEmpty) return;
    web.HTMLElement? tabbable;
    for (final el in items) {
      if (active != null && el.strictEquals(active).toDart) tabbable = el;
    }
    tabbable ??= items.firstWhere(
        (el) => el.getAttribute('aria-checked') == 'true',
        orElse: () => items.first);
    for (final el in items) {
      el.tabIndex = el.strictEquals(tabbable).toDart ? 0 : -1;
    }
  }

  @override
  web.HTMLElement build() {
    content
      ..tabIndex = -1
      ..setAttribute('role', 'menu');
    toggleClass(content, 'dropdown-content widget-radius', true);

    final wrapper = h('div', children: [triggerNode, content]);
    triggerButton
      ..setAttribute('aria-haspopup', 'menu')
      ..setAttribute('aria-expanded', 'false');
    listen(triggerButton, 'click', (_) => setOpen(!isOpen));

    listen<web.FocusEvent>(wrapper, 'focusout', (e) {
      if (!isOpen || forcedOpen?.call() != null) return;
      final next = e.relatedTarget;
      if (next == null ||
          !next.isA<web.Node>() ||
          !wrapper.contains(next as web.Node)) {
        if (ctx.ui.openDropdown.value == id) ctx.ui.openDropdown.value = null;
      }
    });
    listen<web.FocusEvent>(wrapper, 'focusin', (e) {
      final t = e.target;
      if (t != null &&
          t.isA<web.Element>() &&
          (t as web.Element).matches(_itemSelector)) {
        _roving(t);
      }
    });
    listen<web.KeyboardEvent>(wrapper, 'keydown', _onKeyDown);

    d.watch([ctx.ui.openDropdown], () {
      final open = isOpen;
      wrapper.className = cn([
        'dropdown focus-within:**:data-[slot=tooltip-content]:hidden',
        open ? 'dropdown-open' : 'dropdown-close',
        cls,
      ]);
      triggerButton.setAttribute('aria-expanded', '$open');
      if (open) _roving(ctx.activeElement);
    });
    return wrapper;
  }

  /// Reaplica o estado aberto (quando [forcedOpen] muda por fora).
  void refresh() => ctx.ui.openDropdown.notify();

  void _onKeyDown(web.KeyboardEvent e) {
    if (!isOpen) return;
    if (e.key == 'Escape') {
      e.stopPropagation();
      setOpen(false);
      return;
    }
    const keys = {'ArrowDown', 'ArrowUp', 'Home', 'End'};
    if (!keys.contains(e.key)) return;
    final items = _items();
    if (items.isEmpty) return;
    e.preventDefault();
    final active = ctx.activeElement;
    var index = -1;
    for (var i = 0; i < items.length; i++) {
      if (active != null && items[i].strictEquals(active).toDart) index = i;
    }
    var next = index;
    switch (e.key) {
      case 'ArrowDown':
        next = index < items.length - 1 ? index + 1 : 0;
      case 'ArrowUp':
        next = index > 0 ? index - 1 : items.length - 1;
      case 'Home':
        next = 0;
      case 'End':
        next = items.length - 1;
    }
    items[next].focus();
  }
}

/// Foco preso dentro de [container] com Tab/Shift+Tab (`trapTabFocus`).
void trapTabFocus(AppContext ctx, web.Element? container, web.KeyboardEvent e) {
  if (e.key != 'Tab' || container == null) return;
  e.stopPropagation();
  const selector = 'a[href],button:not([disabled]),input:not([disabled]),'
      'select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])';
  final list = container.querySelectorAll(selector);
  final focusable = <web.HTMLElement>[
    for (var i = 0; i < list.length; i++)
      if ((list.item(i)! as web.Element).closest('[inert]') == null &&
          (list.item(i)! as web.Element).getClientRects().length > 0)
        list.item(i)! as web.HTMLElement,
  ];
  if (focusable.isEmpty) {
    e.preventDefault();
    return;
  }
  final first = focusable.first;
  final last = focusable.last;
  final active = ctx.activeElement;
  final inside = active != null && container.contains(active);
  final atBoundary = e.shiftKey
      ? (!inside || first.strictEquals(active).toDart)
      : (!inside || last.strictEquals(active).toDart);
  if (!atBoundary) return;
  e.preventDefault();
  (e.shiftKey ? last : first).focus(web.FocusOptions(preventScroll: true));
}

/// Diálogo do painel (`ui/dialog.tsx`). Montado no `#vlibras-app-panel`,
/// pausa o player ao abrir e retoma ao fechar, como o original.
class Dialog extends Component {
  final String title;
  final String? titleIcon;
  final String closeLabel;
  final bool nested;
  final String? contentCls;
  final List<web.Node?> Function(Dialog dialog) body;
  final List<web.Node?> Function(Dialog dialog)? headerExtra;
  final void Function()? onClosed;

  web.Element? _trigger;
  bool _closing = false;
  late final web.HTMLElement _content;
  late final web.HTMLElement _header;

  Dialog(
    super.ctx, {
    required this.title,
    this.titleIcon,
    this.closeLabel = 'Fechar diálogo',
    this.nested = false,
    this.contentCls,
    required this.body,
    this.headerExtra,
    this.onClosed,
  });

  static int _seq = 0;

  @override
  web.HTMLElement build() {
    final titleId = 'vlibras-dialog-title-${_seq++}';
    final closeBtn = button(
      variant: 'ghost',
      size: responsiveSize(ctx, 'icon-sm', 'icon-xs'),
      label: closeLabel,
      attrs: {'data-slot': 'dialog-close'},
      children: [icon(ctx, 'x')],
      onClick: close,
    );
    _header = h('div',
        attrs: {'data-slot': 'dialog-header'},
        cls: 'relative flex items-start gap-2 border-b p-2.5 mobile:py-2 pl-4',
        children: [
          h('h3',
              id: titleId,
              attrs: {'data-slot': 'dialog-title'},
              cls:
                  'relative mt-0.75 mr-auto flex items-center gap-1.5 overflow-hidden font-semibold mobile:text-sm text-base leading-normal',
              children: [
                if (titleIcon != null)
                  icon(ctx, titleIcon!,
                      cls:
                          'relative -bottom-px mobile:size-4.5 size-5 shrink-0'),
                h('div', cls: 'truncate break-all', text: title),
              ]),
          ...?headerExtra?.call(this),
          closeBtn,
        ]);
    _content = h('div',
        attrs: {
          'data-slot': 'dialog-content',
          'role': 'dialog',
          'aria-modal': 'true',
          'aria-labelledby': titleId,
          'tabindex': '-1',
        },
        style: {'box-shadow': '0 -5px 10px -5px rgba(0, 0, 0, 0.15)'},
        cls: cn([
          'dialog-content widget-radius relative flex max-h-full w-full animate-move-up flex-col border bg-background',
          'transition-[margin] duration-500 ease-in-out group-data-[state=close]:-mb-100',
          contentCls,
        ]),
        children: [_header, ...body(this)]);
    listen<web.MouseEvent>(_content, 'click', (e) => e.stopPropagation());

    final wrapper = h('div',
        attrs: {'data-slot': 'dialog-wrapper', 'data-state': 'open'},
        cls: cn([
          'group absolute inset-0 z-99999 flex items-end bg-black/20',
          if (nested) 'bg-transparent!',
        ]),
        children: [_content]);
    listen<web.MouseEvent>(wrapper, 'click', (_) => close());
    listen<web.KeyboardEvent>(wrapper, 'keydown', (e) {
      if (e.key == 'Escape') {
        e.stopPropagation();
        close();
        return;
      }
      trapTabFocus(ctx, _content, e);
    });
    return wrapper;
  }

  /// Monta o diálogo no painel.
  void open() {
    _trigger = ctx.activeElement;
    ctx.panel.append(element);
    ctx.ui.dialogDepth.value++;
    if (!nested) {
      setInert(ctx.content, true);
      if (ctx.playerState.status.value == PlayerStatus.playing) {
        ctx.player.pause();
      }
    }
    // Começar a tocar fecha o diálogo (a tradução inline reabre depois).
    var skipFirst = true;
    d.watch([ctx.playerState.status], () {
      if (skipFirst) {
        skipFirst = false;
        return;
      }
      if (ctx.playerState.status.value == PlayerStatus.playing) close();
    });
    d.add(ctx.registry
        .frame(() => _content.focus(web.FocusOptions(preventScroll: true))));
  }

  void close() {
    if (_closing || isDisposed) return;
    _closing = true;
    element.setAttribute('data-state', 'close');
    ctx.ui.dialogDepth.value--;
    if (!nested) {
      setInert(ctx.content, false);
      final w = ctx.widget;
      final p = ctx.playerState;
      if (w.isPausedByUser.value != true &&
          (p.gloss.value != null || !p.isWelcomeFinished.value)) {
        ctx.registry.timer(const Duration(milliseconds: 300), () {
          if (ctx.playerState.status.value != PlayerStatus.playing) {
            ctx.player.play();
          }
        });
      }
    }
    final trigger = _trigger;
    ctx.registry.timer(const Duration(milliseconds: 150), () {
      dispose();
      if (trigger != null && trigger.isConnected) {
        (trigger as web.HTMLElement)
            .focus(web.FocusOptions(preventScroll: true));
      }
      onClosed?.call();
    });
  }
}
