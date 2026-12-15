// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'config.dart';
import 'persistence.dart';
import 'reactive.dart';

/// Estado do painel (port de `use-widget.store.ts`).
class WidgetState {
  final isOpen = Signal(false);
  final isExpanded = Signal(false);
  final isTranslating = Signal(false);
  final text = Signal<String?>(null);
  final opacity = Signal<double>(1);
  final position = Signal(VLibrasPosition.right);
  final isPausedByUser = Signal<bool?>(null);

  /// `false` depois de `VLibras.disable()`.
  final enabled = Signal(true);

  final PersistedSlot? _slot;

  WidgetState({PersistedSlot? slot, VLibrasPosition? position}) : _slot = slot {
    if (position != null) this.position.value = position;
    final saved = slot?.read() ?? const {};
    final opacity = saved['opacity'];
    if (opacity is num) this.opacity.value = opacity.toDouble().clamp(0, 1);
  }

  /// Grava `isOpen` e `opacity`, como o `partialize` do original.
  void persist() {
    _slot?.write({'isOpen': isOpen.value, 'opacity': opacity.value});
  }

  void dispose() {
    for (final s in <Signal<Object?>>[
      isOpen,
      isExpanded,
      isTranslating,
      text,
      opacity,
      position,
      isPausedByUser,
      enabled,
    ]) {
      s.dispose();
    }
  }
}

/// Tema visual.
enum VLibrasTheme { light, dark }

/// Tema persistido como texto puro (`@vlibras-theme`).
class ThemeState {
  final Signal<VLibrasTheme> theme;
  final PreferenceStore? _prefs;

  ThemeState([this._prefs]) : theme = Signal(_read(_prefs));

  static VLibrasTheme _read(PreferenceStore? prefs) =>
      prefs?.readRaw(PersistedKey.theme) == 'dark'
          ? VLibrasTheme.dark
          : VLibrasTheme.light;

  bool get isDark => theme.value == VLibrasTheme.dark;

  void setTheme(VLibrasTheme value) {
    theme.value = value;
    _prefs?.writeRaw(PersistedKey.theme, value.name);
  }

  void toggle() => setTheme(isDark ? VLibrasTheme.light : VLibrasTheme.dark);
}

/// Telas cheias do painel.
enum WidgetScreen { main, about, dictionary }

/// Ação oferecida depois da reprodução ("Reabrir Tradutor" etc.), port de
/// `use-callback.store.ts`.
class CallbackAction {
  final void Function() action;
  final String? label;
  final String? icon;

  /// Executa sozinho quando o player volta a ficar ocioso.
  final bool auto;

  const CallbackAction(this.action, {this.label, this.icon, this.auto = false});
}

/// Sinais de UI compartilhados entre componentes.
class UiState {
  final screen = Signal(WidgetScreen.main);

  /// Dropdown aberto (id) — só um por vez, como o `overlayStore`.
  final openDropdown = Signal<String?>(null);
  final callback = Signal<CallbackAction?>(null);
  final guideOpen = Signal(false);

  /// Diálogo aberto no painel (só um nível, além do aninhado).
  final dialogDepth = Signal(0);

  void closeDropdown() => openDropdown.value = null;

  void dispose() {
    screen.dispose();
    openDropdown.dispose();
    callback.dispose();
    guideOpen.dispose();
    dialogDepth.dispose();
  }
}
