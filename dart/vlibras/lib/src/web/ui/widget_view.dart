// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:math' as math;

import 'package:web/web.dart' as web;

import '../../core/analytics.dart';
import '../../core/config.dart';
import '../../core/player/data.dart' show Emotion, playerSpeeds;
import '../../core/player/player_controller.dart';
import '../../core/reactive.dart';
import '../../core/widget_state.dart';
import '../app_context.dart';
import '../capture/text_capture.dart';
import 'dialogs.dart';
import 'dom.dart';
import 'kit.dart';
import 'screens.dart';

/// Botão "mãozinha" que toca uma glosa fixa da interface
/// (`inline-translator-button`).
web.HTMLButtonElement inlineTranslator(AppContext ctx, String gloss,
    {String? label, void Function()? onFinish, String? cls}) {
  final b = h('button',
      cls: cn([
        'pointer-events-auto relative -bottom-1 inline cursor-pointer rounded-sm p-0.5 hover:text-primary',
        cls,
      ]),
      attrs: {
        'type': 'button',
        'aria-label': label != null ? 'Traduzir: $label' : 'Traduzir texto',
      },
      children: [
        icon(ctx, 'hands', cls: 'size-4')
      ]) as web.HTMLButtonElement;
  listen(b, 'click', (_) {
    ctx.ui.callback.value = null;
    ctx.player.playStatic(gloss);
    if (onFinish != null) {
      ctx.registry.timer(const Duration(milliseconds: 300), () {
        ctx.ui.callback.value = CallbackAction(onFinish, auto: true);
      });
    }
  });
  return b;
}

/// Ações de player, rótulo e ícone por situação (`status-map.ts`).
const _statusMap = <PlayerStatus, (String, String)>{
  PlayerStatus.idle: ('Repetir', 'repeat'),
  PlayerStatus.paused: ('Reproduzir', 'play'),
  PlayerStatus.playing: ('Pausar', 'pause'),
  PlayerStatus.stopped: ('Em espera', 'waiting'),
};

/// Raiz visual do widget (`app.tsx` + `components/content`).
class WidgetView extends Component {
  final web.HTMLElement playerSlot;
  final void Function() onRequestClose;

  late final web.HTMLElement app;
  late final web.HTMLElement panel;

  WidgetView(super.ctx,
      {required this.playerSlot, required this.onRequestClose});

  @override
  web.HTMLElement build() {
    final content = h('div', id: 'vlibras-app-content', cls: 'flex flex-col');
    final inner = h('div', cls: 'contents', children: [
      child(HeaderView(ctx, onClose: onRequestClose)).element,
      playerSlot,
      child(UtilitiesView(ctx)).element,
      child(ControlsView(ctx)).element,
    ]);
    final consent = child(ConsentBanner(ctx));
    content
      ..append(inner)
      ..append(consent.element);

    final background = h('div',
        cls:
            'sm:widget-radius absolute inset-0 -z-50 bg-[#f8f8f8] dark:bg-[#222222]');
    final loading = child(UnityLoadingView(ctx));
    final badge = h('output',
        cls:
            'absolute bottom-15 left-1/2 grid -translate-x-1/2 animate-move-up place-content-center rounded-full border bg-background p-0.5 pr-2',
        children: [
          h('span',
              cls:
                  'flex items-center gap-1 font-semibold text-primary text-xs dark:text-secondary-foreground',
              children: [
                spinner(cls: 'size-4 text-current'),
                txt('Traduzindo...'),
              ]),
        ]);

    panel = h('section',
        id: 'vlibras-app-panel',
        attrs: {'tabindex': '-1', 'aria-label': 'Painel VLibras'},
        children: [content, loading.element, badge, background]);
    ctx.panel = panel;
    ctx.content = content;
    listen<web.KeyboardEvent>(
        panel, 'keydown', (e) => trapTabFocus(ctx, panel, e));

    app = h('div', id: 'vlibras-app', children: [panel]);
    listen<web.KeyboardEvent>(app, 'keydown', (e) {
      if (e.key != 'Escape') return;
      onRequestClose();
      ctx.player.pause();
    });

    final w = ctx.widget;
    final p = ctx.playerState;
    d.watch([w.isOpen, w.isExpanded, w.position, ctx.ui.screen], () {
      final open = w.isOpen.value;
      final left = w.position.value == VLibrasPosition.left;
      app.className = cn([
        'group/widget fixed z-2147483647 transition-all',
        if (!open) 'opacity-0',
        left
            ? 'top-1/2 left-2 -translate-y-1/2 animate-move-left'
            : 'top-1/2 right-2 -translate-y-1/2 animate-move-right',
        if (!open && left) '-left-200',
        if (!open && !left) '-right-200',
        if (w.isExpanded.value && open)
          'w-dvw max-w-dvw sm:h-auto sm:w-xl sm:[--player-height:800px] max-sm:inset-x-0! mobile:translate-none! mobile:transform-none! [--player-height:calc(100dvh-52px)] mobile:inset-0 mobile:rounded-none! mobile:border-none!',
      ]);
      setInert(app, !open);
      panel.className = cn([
        'widget-radius relative z-2147483647 h-fit expanded:w-full w-(--widget-width) overflow-hidden shadow-lg expanded:max-sm:rounded-none!',
        if (ctx.ui.screen.value != WidgetScreen.main)
          'outline-2 outline-border outline-solid',
      ]);
    });
    d.watch([p.isLoaded, ctx.ui.screen], () {
      final hidden =
          !p.isLoaded.value || ctx.ui.screen.value != WidgetScreen.main;
      toggleClass(content, 'opacity-0', hidden);
      setInert(content, ctx.ui.screen.value != WidgetScreen.main);
    });
    d.watch([w.opacity], () {
      background.style.opacity = '${(w.opacity.value * 100).round()}%';
    });
    d.watch([w.isTranslating], () {
      badge.style.display = w.isTranslating.value ? '' : 'none';
    });
    d.watch([p.isLoaded], () {
      loading.element.style.display = p.isLoaded.value ? 'none' : '';
    });

    final screens = Outlet(h('div', cls: 'contents'));
    panel.append(screens.element);
    d.watch([ctx.ui.screen], () {
      switch (ctx.ui.screen.value) {
        case WidgetScreen.main:
          screens.clear();
        case WidgetScreen.about:
          screens.render([AboutScreen(ctx)]);
        case WidgetScreen.dictionary:
          screens.render([DictionaryScreen(ctx)]);
      }
    });
    d.add(screens.clear);
    return app;
  }
}

/// Cabeçalho (`components/header`).
class HeaderView extends Component {
  final void Function() onClose;
  HeaderView(super.ctx, {required this.onClose});

  @override
  web.HTMLElement build() {
    final menuButton = button(
        id: 'header-menu-button',
        label: 'Menu de opções',
        size: responsiveSize(ctx, 'icon', 'icon-sm'),
        children: [icon(ctx, 'menu')],
        attrs: {'tabindex': '0'});

    web.HTMLElement option(
        String label, String iconName, void Function() onClick) {
      final b = button(
          variant: 'outline-gov',
          size: responsiveSize(ctx, 'icon', 'icon-sm'),
          label: label,
          attrs: {'role': 'menuitem'},
          children: [icon(ctx, iconName, cls: 'mobile:size-5 size-5.5')],
          onClick: () {
            ctx.ui.closeDropdown();
            onClick();
          });
      return h('div',
          attrs: {'role': 'presentation'},
          cls:
              'flex w-auto animate-move-left items-center gap-1 [&_button]:rounded-full [&_button]:border-border [&_button]:bg-background [&_button]:shadow-md [&_button]:hover:bg-muted',
          children: [
            b,
            h('span',
                attrs: {'aria-hidden': 'true'},
                cls:
                    'flex h-7 w-fit items-center justify-center whitespace-nowrap rounded-full border border-border bg-background px-2.5 py-1 text-xs shadow-md',
                text: label),
          ]);
    }

    final menu = child(Dropdown(ctx,
        cls: 'dropdown-bottom',
        showOverlay: false,
        triggerButton: menuButton,
        content: h('div',
            cls: 'mt-4 space-y-1 [&_button]:dark:text-secondary-foreground',
            children: [
              option(
                  'Tradutor', 'translator', () => TranslatorDialog.show(ctx)),
              option('Dicionário', 'dictionary',
                  () => ctx.ui.screen.value = WidgetScreen.dictionary),
              option('Sobre o VLibras', 'info',
                  () => ctx.ui.screen.value = WidgetScreen.about),
            ])));

    final expandButton = button(
        size: responsiveSize(ctx, 'icon', 'icon-sm'),
        cls: 'z-1',
        onClick: () {
          final next = !ctx.widget.isExpanded.value;
          ctx.widget.isExpanded.value = next;
          if (next) ctx.analytics.trackEvent('expanded');
        });
    d.watch([ctx.widget.isExpanded], () {
      final expanded = ctx.widget.isExpanded.value;
      expandButton.setAttribute(
          'aria-label', expanded ? 'Diminuir' : 'Expandir');
      setChildren(expandButton, [icon(ctx, expanded ? 'collapse' : 'expand')]);
    });
    final expand = child(Tooltip(ctx,
        trigger: expandButton,
        content: () => ctx.widget.isExpanded.value ? 'Diminuir' : 'Expandir',
        deps: [ctx.widget.isExpanded],
        placement: 'bottom',
        align: 'end',
        arrow: 'top-right',
        offset: 2,
        cls: 'whitespace-nowrap'));

    final overlay = _dropdownOverlay(ctx, d);

    return h('div',
        cls: 'relative bottom-auto z-50 bg-primary px-2 py-1.5',
        children: [
          h('div',
              cls:
                  'pointer-events-none flex w-full items-center justify-between gap-1 **:data-[highlight=true]:animate-highlight-primary-foreground [&_button]:pointer-events-auto',
              children: [
                menu.element,
                h('div', cls: 'mr-2 ml-1', children: [
                  h('span',
                      cls: 'absolute inset-y-0 w-px bg-primary-foreground/30'),
                ]),
                h('div', cls: 'mr-2 flex items-center gap-1.5', children: [
                  h('div',
                      cls:
                          'flex size-5.5 items-end justify-center rounded-full bg-primary-foreground text-primary',
                      children: [icon(ctx, 'icaro', cls: 'size-4.5')]),
                  h('span',
                      cls:
                          'whitespace-nowrap font-semibold text-primary-foreground text-sm',
                      text: 'VLibras'),
                ]),
                h('div', cls: 'h-4 w-full'),
                h('div',
                    id: 'header-actions',
                    cls:
                        'flex items-center gap-1 [&_button]:not-hover:bg-transparent',
                    children: [
                      expand.element,
                      button(
                          label: 'Fechar VLibras',
                          size: responsiveSize(ctx, 'icon', 'icon-sm'),
                          cls: 'z-1',
                          children: [icon(ctx, 'x')],
                          onClick: () {
                            onClose();
                            ctx.player.pause();
                          }),
                    ]),
              ]),
          overlay,
        ]);
  }
}

/// Camada que fecha o dropdown aberto ao clicar fora (`app-overlay`).
web.HTMLElement _dropdownOverlay(AppContext ctx, Disposables disposables) {
  final overlay = h('div', cls: 'absolute inset-0 z-50');
  listen(overlay, 'click', (_) => ctx.ui.closeDropdown());
  disposables.watch([ctx.ui.openDropdown], () {
    overlay.style.display = ctx.ui.openDropdown.value == null ? 'none' : '';
  });
  return overlay;
}

/// Barra de controles (`components/controls`).
class ControlsView extends Component {
  ControlsView(super.ctx);

  @override
  web.HTMLElement build() {
    final p = ctx.playerState;

    // Ação principal.
    final mainButton = button(
        variant: 'ghost-gov',
        size: responsiveSize(ctx, 'icon', 'icon-sm'),
        attrs: {'data-slot': 'main-action'},
        onClick: () {
          final status = p.status.value;
          if (status == PlayerStatus.idle) {
            ctx.player.repeat();
          } else if (status == PlayerStatus.paused) {
            ctx.player.play();
          } else if (status == PlayerStatus.playing) {
            ctx.player.pause();
          }
          ctx.widget.isPausedByUser.value = status == PlayerStatus.playing;
        });
    d.watch([p.status, p.gloss, p.isPlayingWelcome], () {
      final (label, iconName) = _statusMap[p.status.value]!;
      mainButton.setAttribute('aria-label', label);
      setChildren(mainButton, [icon(ctx, iconName)]);
      setButtonDisabled(
          mainButton, p.gloss.value == null && !p.isPlayingWelcome.value);
    });
    final main = child(Tooltip(ctx,
        trigger: mainButton,
        content: () => _statusMap[p.status.value]!.$1,
        deps: [p.status],
        disabled: () => p.gloss.value == null,
        placement: 'top',
        align: 'start',
        arrow: 'bottom-left',
        offset: 8));

    // Velocidade.
    final speedLabel = h('span', cls: 'truncate');
    final speedButton = button(
        variant: 'ghost-gov',
        size: responsiveSize(ctx, 'default', 'sm'),
        cls: 'min-w-9 mobile:min-w-8 max-w-16 mobile:max-w-14 px-2',
        children: [
          h('div',
              attrs: {'inert': ''},
              cls:
                  '-mt-0.5 inline-flex truncate font-bold mobile:text-xs text-sm',
              children: [speedLabel, h('span', text: 'x')]),
        ]);
    final speedGroup = h('div',
        attrs: {'role': 'group', 'aria-label': 'Opções de velocidade'},
        cls:
            'space-y-1 p-1 font-semibold text-primary text-sm focus-within:pointer-events-auto focus-within:visible');
    d.watch([p.speed], () {
      final current = p.speed.value;
      speedLabel.textContent = _fmt(current);
      speedButton.setAttribute(
          'aria-label', 'Alterar velocidade, atual ${_fmt(current)}x');
      setChildren(speedGroup, [
        for (final s in playerSpeeds)
          _radioItem(
            label: '${_fmt(s)}x',
            aria: 'Aplicar velocidade ${_fmt(s)}x',
            active: s == current,
            onSelect: () {
              if (s == p.speed.value) return;
              ctx.player.setSpeed(s);
              ctx.analytics.trackEvent('change_speed', {'speed': s});
            },
            cls:
                'w-full cursor-pointer whitespace-nowrap rounded-md px-2 py-1 text-center mobile:text-xs text-sm hover:bg-primary/10',
          ),
      ]);
    });
    final speedTip = child(Tooltip(ctx,
        trigger: speedButton,
        content: () => 'Velocidade',
        placement: 'top',
        arrow: 'bottom',
        offset: 8));
    final speed = child(Dropdown(ctx,
        cls: 'dropdown-center dropdown-top',
        triggerButton: speedButton,
        triggerNode: speedTip.element,
        content: h('div',
            cls: 'mb-4 border bg-background drop-shadow-lg',
            children: [speedGroup])));

    // Emoções.
    final emotionButton = button(
        variant: 'ghost-gov',
        size: responsiveSize(ctx, 'icon', 'icon-sm'),
        cls: 'group relative');
    final emotionGroup = h('div',
        attrs: {'role': 'group', 'aria-label': 'Opções de emoção'},
        cls:
            'relative grid w-full grid-cols-2 gap-x-2 gap-y-1 mobile:gap-y-0! font-semibold text-primary text-sm');
    d.watch([p.emotion], () {
      final current = p.emotion.value;
      final isDefault = current == Emotion.normal;
      emotionButton.setAttribute(
          'aria-label',
          isDefault
              ? 'Alterar emoção'
              : 'Alterar emoção (emoção não padrão selecionada)');
      setChildren(emotionButton, [
        icon(ctx, current.icon),
        if (!isDefault)
          h('span',
              attrs: {'aria-hidden': 'true'},
              cls:
                  'absolute top-0.5 right-0.5 size-2 rounded-full bg-destructive'),
      ]);
      setChildren(emotionGroup, [
        for (final e in Emotion.values)
          h('div', attrs: {
            'role': 'presentation'
          }, children: [
            _radioItem(
              aria: 'Aplicar emoção "${e.label}"',
              active: e == current,
              onSelect: () {
                if (e == p.emotion.value) return;
                ctx.player.setEmotion(e);
                ctx.analytics
                    .trackEvent('change_emotion', {'emotion': e.label});
              },
              cls:
                  'w-full cursor-pointer whitespace-nowrap rounded-md px-2 py-1.5 text-center text-sm hover:bg-primary/10',
              children: [
                h('div',
                    cls:
                        'flex items-center justify-start gap-1.5 *:leading-none',
                    children: [
                      icon(ctx, e.icon, cls: 'mobile:size-4.5 size-5'),
                      h('span', cls: 'mobile:text-xs text-sm', text: e.label),
                    ]),
              ],
            ),
          ]),
      ]);
    });
    final emotionTip = child(Tooltip(ctx,
        trigger: emotionButton,
        content: () => 'Emoções',
        placement: 'top',
        arrow: 'bottom',
        offset: 8));
    final emotions = child(Dropdown(ctx,
        cls: 'dropdown-center dropdown-top',
        triggerButton: emotionButton,
        triggerNode: emotionTip.element,
        content: h('div',
            cls:
                'mb-4 w-[calc(var(--widget-width)-1em)] border bg-background p-1 shadow-lg',
            children: [
              h('div',
                  cls: 'relative flex items-center justify-center',
                  children: [
                    h('span', cls: 'absolute -inset-y-1 w-px bg-border'),
                    emotionGroup,
                  ]),
            ])));

    // Legendas.
    final subtitlesButton = button(
        variant: 'ghost-gov',
        size: responsiveSize(ctx, 'icon', 'icon-sm'),
        onClick: () {
          final was = p.showSubtitles.value;
          ctx.player.toggleSubtitles();
          ctx.analytics.trackEvent(
              'subtitles_toggled', {'status': was ? 'disabled' : 'enabled'});
        });
    String subtitlesLabel() =>
        p.showSubtitles.value ? 'Desativar legendas' : 'Ativar legendas';
    d.watch([p.showSubtitles], () {
      subtitlesButton
        ..setAttribute('aria-label', subtitlesLabel())
        ..setAttribute('aria-pressed', '${p.showSubtitles.value}');
      setChildren(subtitlesButton,
          [icon(ctx, p.showSubtitles.value ? 'subtitle' : 'subtitle-off')]);
    });
    final subtitles = child(Tooltip(ctx,
        trigger: subtitlesButton,
        content: subtitlesLabel,
        deps: [p.showSubtitles],
        placement: 'top',
        align: 'end',
        arrow: 'bottom-right',
        offset: 8,
        cls: 'whitespace-nowrap'));

    // Configurações.
    final settingsButton = button(
        variant: 'ghost-gov',
        size: responsiveSize(ctx, 'icon', 'icon-sm'),
        label: 'Configurações',
        attrs: {'aria-haspopup': 'dialog'},
        children: [icon(ctx, 'settings')],
        onClick: () => SettingsDialog.show(ctx));
    final settings = child(Tooltip(ctx,
        trigger: settingsButton,
        content: () => 'Configurações',
        placement: 'top',
        align: 'end',
        arrow: 'bottom-right',
        offset: 8,
        cls: 'whitespace-nowrap'));

    final progressFill = h('div',
        attrs: {
          'role': 'progressbar',
          'aria-label': 'Progresso da tradução',
          'aria-valuemin': '0',
          'aria-valuemax': '100',
        },
        cls: 'h-full bg-primary transition-[width]');
    final progress = h('div',
        cls: 'absolute -top-1.75 left-0 h-1.5 w-full',
        children: [progressFill]);
    d.watch([p.countGloss], () {
      final c = p.countGloss.value;
      progress.style.display = (c.count == 0 || c.max == 0) ? 'none' : '';
      final count = c.count + 1;
      final pct = count / math.max(c.max, count) * 100;
      progressFill
        ..style.width = '$pct%'
        ..setAttribute('aria-valuenow', '${pct.round()}')
        ..setAttribute('aria-valuetext', '${pct.round()}%');
      toggleClass(progressFill, 'rounded-r-full', pct < 100);
    });

    final bar = h('div', children: [
      progress,
      h('div',
          cls:
              'pointer-events-none grid w-full grid-cols-5 items-center gap-1 [&_button]:pointer-events-auto [&>div]:col-span-2 [&>div]:grid [&>div]:grid-cols-subgrid [&>div]:justify-items-center [&>div]:rounded',
          children: [
            h('div',
                id: 'main-action-speed-options',
                children: [main.element, speed.element]),
            h('div',
                id: 'emotions-subtitles-options',
                children: [emotions.element, subtitles.element]),
            h('div',
                id: 'settings-option',
                cls: 'col-span-1!',
                children: [settings.element]),
          ]),
      _dropdownOverlay(ctx, d),
    ]);
    d.watch([ctx.widget.isOpen], () {
      bar.className = cn([
        if (!ctx.widget.isOpen.value) '-bottom-20!',
        'relative z-50 animate-move-up border-t bg-background px-2 py-1.5 transition-[bottom] ease-in-out',
        '[&_button]:z-1 [&_button]:not-hover:bg-transparent [&_button]:dark:text-secondary-foreground **:[[role=button]]:not-hover:bg-transparent **:[[role=button]]:dark:text-secondary-foreground',
        '-mt-13 **:data-[highlight=true]:animate-highlight-primary',
      ]);
    });
    return bar;
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  web.HTMLElement _radioItem({
    String? label,
    required String aria,
    required bool active,
    required void Function() onSelect,
    required String cls,
    List<web.Node?> children = const [],
  }) {
    final b = h('button',
        attrs: {
          'type': 'button',
          'role': 'menuitemradio',
          'aria-checked': '$active',
          'aria-label': aria,
        },
        cls: cn([
          cls,
          if (active)
            'pointer-events-none bg-primary! text-primary-foreground! outline-1 outline-primary outline-solid',
        ]),
        text: label,
        children: children);
    listen(b, 'click', (_) => onSelect());
    listen<web.KeyboardEvent>(b, 'keydown', (e) {
      if (e.key == 'Enter' || e.key == ' ') {
        e.preventDefault();
        onSelect();
      }
    });
    return b;
  }
}

/// Botões sobre o player: pular, trocar avatar, reabrir (`utilities`).
class UtilitiesView extends Component {
  UtilitiesView(super.ctx);

  static const _avatars = [
    (VLibrasAvatar.icaro, 'icaro.webp'),
    (VLibrasAvatar.hosana, 'hosana.webp'),
    (VLibrasAvatar.guga, 'guga.webp'),
  ];

  @override
  web.HTMLElement build() {
    final p = ctx.playerState;
    final w = ctx.widget;
    final left = Outlet(
        h('div', cls: 'mr-auto flex flex-wrap-reverse items-center gap-1.5'));
    final right = Outlet(h('div', cls: 'ml-auto flex items-center gap-2'));
    final root = h('div',
        cls:
            'absolute expanded:inset-x-4! inset-x-3 mobile:inset-x-2 bottom-15 expanded:bottom-16! mobile:bottom-13 flex animate-move-up items-end justify-end gap-1.5 [&_button]:dark:text-secondary-foreground',
        children: [left.element, right.element]);

    String pillSize() =>
        w.isExpanded.value ? 'default' : (ctx.isMobile.value ? 'xs' : 'sm');
    const pill =
        'animate-move-up rounded-full bg-background! font-semibold text-primary hover:bg-muted!';

    // Callback automático quando o player volta a ficar ocioso.
    d.watch([p.status], () {
      if (p.status.value != PlayerStatus.idle) return;
      final cb = ctx.ui.callback.value;
      if (cb != null && cb.auto) {
        ctx.ui.callback.value = null;
        cb.action();
      }
    }, immediate: false);

    d.watch([
      p.status,
      p.isGlossTranslated,
      p.isPlayingWelcome,
      p.isWelcomeFinished,
      w.isTranslating,
      w.text,
      w.isExpanded,
      ctx.ui.callback,
      ctx.ui.guideOpen,
      p.avatar,
    ], () {
      final status = p.status.value;
      root.style.display = w.isTranslating.value ? 'none' : '';
      final cb = ctx.ui.callback.value;
      final idle = status == PlayerStatus.idle;
      final showCallback = cb != null && cb.label != null && idle;
      final showSkip = p.isPlayingWelcome.value ||
          ((status == PlayerStatus.playing || status == PlayerStatus.paused) &&
              !ctx.ui.guideOpen.value);
      final showAvatar = p.isWelcomeFinished.value && idle;
      final showFeedback =
          idle && p.isGlossTranslated.value && (w.text.value ?? '').isNotEmpty;

      left.render([
        if (showCallback)
          button(
              variant: 'outline',
              size: pillSize(),
              cls: pill,
              children: [
                if (cb.icon != null) icon(ctx, cb.icon!),
                txt(cb.label!),
              ],
              onClick: () {
                ctx.ui.callback.value = null;
                cb.action();
              }),
        if (showFeedback)
          button(
              variant: 'outline',
              size: pillSize(),
              cls: pill,
              attrs: {'aria-haspopup': 'dialog'},
              children: [icon(ctx, 'like'), txt('Avaliar')],
              onClick: () => FeedbackDialog.show(ctx)),
      ]);
      right.render([
        if (showSkip)
          button(
              variant: 'outline',
              size: pillSize(),
              cls: pill,
              children: [icon(ctx, 'skip'), txt('Pular')],
              onClick: () {
                w.text.value = null;
                ctx.player.stop();
              }),
        if (showAvatar) _AvatarMenu(ctx),
      ]);
    });
    d.add(left.clear);
    d.add(right.clear);
    return root;
  }
}

class _AvatarMenu extends Component {
  _AvatarMenu(super.ctx);

  @override
  web.HTMLElement build() {
    final current = ctx.playerState.avatar.value;
    final trigger = button(
        variant: 'outline',
        size: 'icon',
        id: 'toggle-avatar-button',
        label: 'Alterar avatar',
        cls:
            'rounded-full bg-background text-primary hover:bg-muted! data-[highlight=true]:animate-highlight-primary',
        children: [icon(ctx, current.id, cls: 'size-5.5')]);
    final tip = child(Tooltip(ctx,
        trigger: trigger,
        content: () => 'Alterar avatar',
        placement: 'top',
        align: 'end',
        arrow: 'bottom-right',
        cls: 'whitespace-nowrap'));
    final group = h('div',
        attrs: {'role': 'group', 'aria-label': 'Opções de avatar'},
        cls: 'mb-2 space-y-2',
        children: [
          for (final (avatar, file) in UtilitiesView._avatars)
            if (avatar != current)
              h('div',
                  attrs: {'role': 'presentation'},
                  cls: 'flex animate-move-up items-center justify-end gap-1',
                  children: [
                    h('span',
                        attrs: {'aria-hidden': 'true'},
                        cls:
                            'flex h-7 w-fit items-center justify-center whitespace-nowrap rounded-full border border-foreground/20 bg-background px-2.5 py-1 text-xs capitalize',
                        text: avatar.id),
                    button(
                        variant: 'outline',
                        size: 'icon',
                        cls: 'rounded-full bg-background hover:bg-muted!',
                        label: 'Alterar avatar para ${avatar.id}',
                        attrs: {'role': 'menuitem'},
                        children: [
                          h('img', attrs: {
                            'src': ctx.asset('images/avatars/$file'),
                            'alt': '',
                          }),
                        ],
                        onClick: () {
                          ctx.ui.closeDropdown();
                          ctx.player.toggleAvatar(avatar);
                          ctx.analytics.trackEvent(
                              'avatar_selected', {'avatar': avatar.id});
                        }),
                  ]),
        ]);
    return child(Dropdown(ctx,
            cls:
                'dropdown-top dropdown-end z-1 h-9 animate-move-up [&_button]:shadow-md',
            showOverlay: false,
            triggerButton: trigger,
            triggerNode: tip.element,
            content: group))
        .element;
  }
}

/// Tela de carregamento do Unity (`unity-loading`).
class UnityLoadingView extends Component {
  UnityLoadingView(super.ctx);

  @override
  web.HTMLElement build() {
    final p = ctx.playerState;
    final bar = h('span',
        cls: 'block h-full rounded-full bg-primary transition-[width]');
    final progress = h('div',
        attrs: {
          'role': 'progressbar',
          'aria-label': 'Carregamento do player',
          'aria-valuemin': '0',
          'aria-valuemax': '100',
        },
        cls: 'bottom-4 h-2 w-44 rounded-full bg-foreground/10',
        children: [bar]);
    final status = Outlet(h('div', cls: 'contents'));
    var starting = false;

    d.watch([p.progress, p.isBroken], () {
      final value = p.progress.value;
      bar.style.width = '$value%';
      progress
        ..setAttribute('aria-valuenow', '$value')
        ..setAttribute('aria-valuetext', '$value%');
      toggleClass(progress, 'invisible bg-destructive', p.isBroken.value);
      if (value == 100 && !starting) {
        d.add(ctx.registry.timer(const Duration(seconds: 1), () {
          starting = true;
          p.progress.notify();
        }));
      }
      status.render([
        if (starting && !p.isBroken.value)
          h('output',
              cls:
                  'absolute bottom-8 animate-move-up font-semibold text-muted-foreground text-xs',
              text: 'Iniciando...'),
        if (value == 0 && !p.isBroken.value)
          spinner(cls: 'absolute bottom-8', size: 16),
        if (p.isBroken.value)
          h('div',
              cls:
                  'absolute inset-x-6 top-auto bottom-4 flex animate-move-up flex-col items-center gap-2',
              children: [
                h('p',
                    attrs: {'role': 'alert'},
                    cls: 'font-semibold text-muted-foreground text-xs',
                    text: 'Não foi possível carregar o player.'),
                button(
                    size: 'xs',
                    cls: 'rounded-full',
                    children: [txt('Tentar novamente')],
                    onClick: () => ctx.retryPlayer()),
              ]),
      ]);
    });
    d.add(status.clear);

    return h('div',
        cls:
            'widget-radius absolute inset-0 z-9999999 flex flex-col items-center justify-between border bg-background p-4',
        children: [
          button(
              variant: 'ghost',
              size: 'icon-sm',
              label: 'Fechar',
              cls: 'absolute top-2 right-2',
              children: [icon(ctx, 'x')],
              onClick: () => ctx.widget.isOpen.value = false),
          h('div',
              cls: 'grid place-content-center rounded-full border px-2 py-1',
              children: [icon(ctx, 'govbr', colored: true, cls: 'h-4 w-12')]),
          h('div', cls: '-mt-4 flex flex-col items-center', children: [
            h('div',
                cls:
                    'mb-2 overflow-hidden rounded-full border-6 border-primary/30',
                children: [
                  h('div',
                      cls:
                          'relative flex mobile:size-18 size-20 justify-center overflow-hidden rounded-full bg-primary',
                      children: [
                        icon(ctx, 'icaro',
                            cls:
                                'absolute bottom-0 mobile:size-14 size-15 text-primary-foreground'),
                      ]),
                ]),
            h('p',
                cls: 'mobile:mb-1 font-bold mobile:text-sm text-base',
                text: 'VLibras Widget'),
            h('span',
                cls: 'text-muted-foreground text-xs',
                text: 'v$vlibrasUpstreamVersion'),
          ]),
          status.element,
          progress,
        ]);
  }
}

/// Banner de consentimento do analytics (`consent-banner`). Só aparece com
/// analytics ligado por opt-in e consentimento pendente.
class ConsentBanner extends Component {
  ConsentBanner(super.ctx);

  @override
  web.HTMLElement build() {
    final banner = h('div',
        attrs: {
          'tabindex': '-1',
          'role': 'dialog',
          'aria-modal': 'true',
          'aria-label': 'Consentimento de coleta de dados',
          'aria-describedby': 'vlibras-consent-hint',
        },
        cls:
            'absolute inset-2 top-auto z-100 flex animate-move-up flex-col gap-2 rounded-lg border bg-background p-2.5 text-sm shadow-2xl dark:bg-muted',
        children: [
          h('p', children: [
            txt('Podemos coletar dados anônimos de uso para melhorar o '),
            h('strong', text: 'VLibras'),
            txt('?'),
            inlineTranslator(ctx,
                'COLETAR DADO&INFORMAÇÃO ANÔNIMO USAR MELHORAR VLIBRAS [INTERROGAÇÃO]',
                label: 'Consentimento de coleta de dados'),
          ]),
          h('p',
              id: 'vlibras-consent-hint',
              cls: 'text-muted-foreground text-xs',
              text:
                  'Fechar este aviso ou pressionar Esc equivale a não aceitar.'),
          h('div', cls: '-mx-2.5 min-h-px bg-border'),
          h('div', cls: 'flex justify-end gap-2', children: [
            button(
                variant: 'ghost',
                size: 'sm',
                cls: 'hover:bg-destructive/5 hover:text-destructive',
                children: [txt('Não aceitar')],
                onClick: ctx.consent.decline),
            button(
                size: 'sm',
                children: [txt('Aceitar')],
                onClick: ctx.consent.accept),
          ]),
        ]);
    listen<web.KeyboardEvent>(banner, 'keydown', (e) {
      if (e.key == 'Escape') {
        e.stopPropagation();
        ctx.consent.decline();
        return;
      }
      trapTabFocus(ctx, banner, e);
    });
    final p = ctx.playerState;
    d.watch([ctx.consent.status, p.status, p.gloss, ctx.ui.guideOpen], () {
      final playing =
          p.status.value == PlayerStatus.playing && p.gloss.value != null;
      final visible = ctx.analytics.needsConsent &&
          ctx.consent.status.value == ConsentStatus.pending &&
          !ctx.ui.guideOpen.value &&
          !playing;
      banner.style.display = visible ? '' : 'none';
    });
    return banner;
  }
}

/// Botão "Interagir"/"Acessar link" exibido sobre links e botões clicados
/// com a captura ativa (`text-capture-tooltip`).
class CaptureTooltip extends Component {
  CaptureTooltip(super.ctx);

  InteractiveTarget? _target;
  late web.HTMLButtonElement _button;
  late web.HTMLElement _arrow;

  @override
  web.HTMLElement build() {
    _arrow = h('span');
    _button = button(
        cls:
            'group absolute z-2147483647 h-9 animate-scale rounded-xl px-3 text-primary-foreground shadow-lg hidden',
        onClick: () {
          final t = _target;
          hide();
          if (t != null) ctx.replayClick(t.element);
        });
    return _button;
  }

  void show(InteractiveTarget target) {
    _target = target;
    final isLink = target.isLink;
    setChildren(_button, [
      icon(ctx, isLink ? 'link' : 'touch', cls: 'size-5'),
      h('span',
          cls: 'relative bottom-0.5 whitespace-nowrap font-medium text-sm',
          text: isLink ? 'Acessar link' : 'Interagir'),
      h('span',
          cls:
              'absolute inset-0 -z-1 rounded-xl bg-primary group-hover:brightness-85'),
      _arrow,
    ]);
    _button.classList.remove('hidden');

    // Port de `normalizePosition`.
    final rect = _button.getBoundingClientRect();
    final width = rect.width == 0 ? 160.0 : rect.width;
    final height = rect.height == 0 ? 36.0 : rect.height;
    final e = target.event;
    final viewportH = web.window.innerHeight.toDouble();
    final viewportW = web.window.innerWidth.toDouble();
    final fitsAbove = e.clientY - 12 - 8 - height >= 8;
    final fitsBelow = e.clientY + 12 + 8 + height <= viewportH - 8;
    final above = fitsAbove || !fitsBelow;
    final y = above ? e.pageY - 12 - 8 - height : e.pageY + 12 + 8;
    final maxLeft = viewportW - width - 8;
    final left =
        math.min(math.max(e.clientX - 24.0, 8.0), math.max(maxLeft, 8.0));
    final clampedRight = e.clientX - 24 > maxLeft;
    _button.style
      ..left = '${left + web.window.scrollX}px'
      ..top = '${y}px';
    _arrow.className = cn([
      'absolute -z-2 size-4 -translate-x-1/2 rotate-45 rounded-sm bg-primary brightness-85',
      above ? '-bottom-1.5' : '-top-1.5',
      clampedRight ? 'right-2' : 'left-5',
    ]);
    ctx.registry
        .frame(() => _button.focus(web.FocusOptions(preventScroll: true)));
  }

  void hide() {
    _target = null;
    _button.classList.add('hidden');
  }

  bool get isVisible => _target != null;
}
