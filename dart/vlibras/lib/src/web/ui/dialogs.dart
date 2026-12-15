// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';

import 'package:web/web.dart' as web;

import '../../core/api_client.dart';
import '../../core/events.dart';
import '../../core/player/data.dart' as data;
import '../../core/widget_state.dart';
import '../app_context.dart';
import 'dom.dart';
import 'kit.dart';

/// Diálogo "Tradutor" (`dialogs/translator`): o usuário digita um texto e
/// ele passa pelo mesmo portão da captura (`beforeTranslate`).
abstract final class TranslatorDialog {
  static const maxLength = 500;

  static void show(AppContext ctx, {String? initial}) {
    late final Dialog dialog;
    final textarea = h('textarea',
        id: 'vlibras-translator-input',
        cls:
            'min-h-28 w-full resize-none rounded-lg border bg-background p-2.5 text-sm outline-primary placeholder:text-muted-foreground',
        attrs: {
          'placeholder': 'Digite ou cole um texto para traduzir',
          'maxlength': '$maxLength',
          'aria-label': 'Texto para traduzir',
          'aria-describedby': 'vlibras-translator-hint',
        }) as web.HTMLTextAreaElement;
    textarea.value = initial ?? ctx.widget.text.value ?? '';
    final counter = h('span', cls: 'text-muted-foreground text-xs');
    final submit = button(
        size: responsiveSize(ctx, 'sm', 'xs'),
        children: [icon(ctx, 'translator'), txt('Traduzir')]);

    void refresh() {
      final length = textarea.value.length;
      counter.textContent = '$length/$maxLength';
      setButtonDisabled(submit, textarea.value.trim().isEmpty);
    }

    void run() {
      final text = textarea.value.trim();
      if (text.isEmpty) return;
      ctx.widget.text.value = text;
      ctx.ui.callback.value = CallbackAction(
          () => TranslatorDialog.show(ctx, initial: text),
          label: 'Reabrir Tradutor',
          icon: 'translator');
      ctx.analytics.trackEvent('translator_used', {'length': text.length});
      dialog.close();
      unawaited(ctx.translation
          .translateAndPlay(text, source: TranslationSource.translator));
    }

    listen(textarea, 'input', (_) => refresh());
    listen<web.KeyboardEvent>(textarea, 'keydown', (e) {
      if (e.key == 'Enter' && (e.ctrlKey || e.metaKey)) {
        e.preventDefault();
        run();
      }
    });
    listen(submit, 'click', (_) => run());
    refresh();

    dialog = Dialog(ctx,
        title: 'Tradutor',
        titleIcon: 'translator',
        body: (_) => [
              h('div', cls: 'flex flex-col gap-2 p-3', children: [
                textarea,
                h('div',
                    cls: 'flex items-center justify-between gap-2',
                    children: [
                      h('span',
                          id: 'vlibras-translator-hint',
                          cls: 'text-muted-foreground text-xs',
                          text: 'Ctrl+Enter para traduzir'),
                      counter,
                    ]),
                h('div', cls: 'flex justify-end', children: [submit]),
              ]),
            ]);
    dialog.open();
    ctx.registry.frame(() => textarea.focus());
  }
}

/// Diálogo "Configurações" (`dialogs/settings`).
abstract final class SettingsDialog {
  static void show(AppContext ctx) {
    final p = ctx.playerState;
    late final Dialog dialog;

    web.HTMLElement row(String label, List<web.Node?> controls,
            {String? hint}) =>
        h('div',
            cls:
                'flex items-center justify-between gap-3 border-b px-4 py-2.5 last:border-b-0',
            children: [
              h('div', cls: 'flex flex-col', children: [
                h('span',
                    cls: 'font-semibold mobile:text-xs text-sm', text: label),
                if (hint != null)
                  h('span', cls: 'text-muted-foreground text-xs', text: hint),
              ]),
              h('div', cls: 'flex items-center gap-2', children: controls),
            ]);

    // Tema.
    final themeToggle = h('input',
            cls: 'toggle toggle-sm toggle-primary',
            attrs: {'type': 'checkbox', 'aria-label': 'Tema escuro'})
        as web.HTMLInputElement;
    listen(themeToggle, 'change', (_) {
      ctx.theme.setTheme(
          themeToggle.checked ? VLibrasTheme.dark : VLibrasTheme.light);
      ctx.analytics
          .trackEvent('theme_changed', {'theme': ctx.theme.theme.value.name});
    });

    // Regionalismo.
    final regionLabel = h('span', cls: 'truncate');
    final flag =
        h('img', cls: 'h-4 w-6 rounded-xs object-cover', attrs: {'alt': ''});
    final regionButton = button(
        variant: 'outline',
        size: 'sm',
        cls: 'max-w-40',
        attrs: {'aria-haspopup': 'dialog'},
        children: [flag, regionLabel, icon(ctx, 'chevron-down', cls: 'size-4')],
        onClick: () => _showRegions(ctx));

    // Opacidade.
    final opacity =
        h('input', cls: 'w-28 cursor-pointer accent-primary', attrs: {
      'type': 'range',
      'min': '0',
      'max': '100',
      'step': '5',
      'aria-label': 'Opacidade do fundo',
    }) as web.HTMLInputElement;
    final opacityValue = h('span', cls: 'w-9 text-right text-xs tabular-nums');
    listen(opacity, 'input', (_) {
      final v = (int.tryParse(opacity.value) ?? 100) / 100;
      ctx.widget.opacity.value = v;
      ctx.widget.persist();
    });

    final reset = button(
        variant: 'ghost',
        size: 'sm',
        cls: 'hover:bg-destructive/5 hover:text-destructive',
        children: [icon(ctx, 'rotate-left'), txt('Redefinir')],
        onClick: () {
          ctx.theme.setTheme(VLibrasTheme.light);
          ctx.widget.opacity.value = 1;
          ctx.widget.persist();
          ctx.player.setRegion(data.regions.first);
          ctx.player.setSpeed(1);
          ctx.player.toggleSubtitles(true);
        });

    dialog = Dialog(ctx,
        title: 'Configurações',
        titleIcon: 'settings',
        body: (_) => [
              h('div', cls: 'flex flex-col', children: [
                row('Tema escuro', [themeToggle]),
                row('Regionalismo', [regionButton],
                    hint: 'Sinais próprios de cada estado'),
                row('Opacidade do fundo', [opacity, opacityValue]),
                h('div', cls: 'flex justify-end p-2', children: [reset]),
              ]),
            ]);
    dialog.d.watch([ctx.theme.theme, p.region, ctx.widget.opacity], () {
      themeToggle.checked = ctx.theme.isDark;
      regionLabel.textContent = p.region.value.name;
      flag.setAttribute('src', ctx.asset(p.region.value.flag));
      final pct = (ctx.widget.opacity.value * 100).round();
      opacity.value = '$pct';
      opacityValue.textContent = '$pct%';
    });
    dialog.open();
  }

  static void _showRegions(AppContext ctx) {
    late final Dialog dialog;
    final current = ctx.playerState.region.value;
    dialog = Dialog(ctx,
        title: 'Regionalismo',
        titleIcon: 'worldwide',
        nested: true,
        contentCls: 'max-h-[80%]',
        body: (_) => [
              h('div',
                  attrs: {'role': 'radiogroup', 'aria-label': 'Regiões'},
                  cls: 'grid grid-cols-2 gap-1 overflow-y-auto p-2',
                  children: [
                    for (final r in data.regions)
                      () {
                        final active = r.abbreviation == current.abbreviation;
                        final b = button(
                            variant: active ? 'muted-gov' : 'ghost',
                            size: 'sm',
                            cls: 'justify-start',
                            attrs: {
                              'role': 'radio',
                              'aria-checked': '$active',
                            },
                            children: [
                              h('img',
                                  cls: 'h-4 w-6 rounded-xs object-cover',
                                  attrs: {'src': ctx.asset(r.flag), 'alt': ''}),
                              h('span', cls: 'truncate', text: r.name),
                            ],
                            onClick: () {
                              ctx.player.setRegion(r);
                              ctx.analytics.trackEvent(
                                  'region_changed', {'region': r.abbreviation});
                              dialog.close();
                            });
                        return b;
                      }(),
                  ]),
            ]);
    dialog.open();
  }
}

/// Diálogo "Avaliar" (`dialogs/feedback`): envia a avaliação da tradução
/// ao endpoint `review`. Só existe se houver texto e glosa traduzidos.
abstract final class FeedbackDialog {
  static void show(AppContext ctx) {
    final text = ctx.widget.text.value;
    final gloss = ctx.playerState.gloss.value;
    if (text == null || gloss == null) return;
    late final Dialog dialog;
    bool? good;
    final suggestion = h('textarea',
        cls:
            'min-h-20 w-full resize-none rounded-lg border bg-background p-2.5 text-sm outline-primary',
        attrs: {
          'placeholder': 'Sugira uma tradução melhor (opcional)',
          'aria-label': 'Sugestão de tradução',
        }) as web.HTMLTextAreaElement;
    final status = h('p', attrs: {'role': 'status'}, cls: 'text-xs');
    final send = button(size: 'sm', children: [txt('Enviar')]);
    final upBtn = button(
        variant: 'outline',
        size: 'icon-sm',
        label: 'Tradução boa',
        children: [icon(ctx, 'thumbs-up')]);
    final downBtn = button(
        variant: 'outline',
        size: 'icon-sm',
        label: 'Tradução ruim',
        children: [icon(ctx, 'thumbs-down')]);

    void refresh() {
      upBtn.setAttribute('aria-pressed', '${good == true}');
      downBtn.setAttribute('aria-pressed', '${good == false}');
      toggleClass(upBtn, 'bg-primary/15', good == true);
      toggleClass(downBtn, 'bg-destructive/15', good == false);
      setButtonDisabled(send, good == null);
    }

    listen(upBtn, 'click', (_) {
      good = true;
      refresh();
    });
    listen(downBtn, 'click', (_) {
      good = false;
      refresh();
    });
    listen(send, 'click', (_) async {
      final rating = good;
      if (rating == null) return;
      setButtonDisabled(send, true);
      final result = await ctx.api.sendReview(TranslationReview(
          text: text,
          translation: gloss,
          review: suggestion.value.trim(),
          good: rating));
      if (dialog.isDisposed) return;
      switch (result) {
        case ApiSuccess():
          status.textContent = 'Obrigado pela avaliação!';
          ctx.registry.timer(const Duration(milliseconds: 800), dialog.close);
        case ApiFailure(:final code):
          status.textContent = code.message;
          toggleClass(status, 'text-destructive', true);
          setButtonDisabled(send, false);
      }
    });
    refresh();

    dialog = Dialog(ctx,
        title: 'Avaliar tradução',
        titleIcon: 'like',
        body: (_) => [
              h('div', cls: 'flex flex-col gap-2 p-3', children: [
                h('p', cls: 'text-sm', children: [
                  txt('A tradução de '),
                  h('strong', cls: 'break-words', text: '"$text"'),
                  txt(' ficou boa?'),
                ]),
                h('div', cls: 'flex gap-2', children: [upBtn, downBtn]),
                suggestion,
                h('div',
                    cls: 'flex items-center justify-between gap-2',
                    children: [
                      status,
                      send,
                    ]),
              ]),
            ]);
    dialog.open();
  }
}
