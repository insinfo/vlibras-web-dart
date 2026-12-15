// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

import 'dart:async';
import 'dart:math';

import '../config.dart';
import '../persistence.dart';
import '../reactive.dart';
import 'data.dart';
import 'protocol.dart';

/// Situação da reprodução (`PlayerStatus`).
enum PlayerStatus { idle, playing, paused, stopped }

/// Contador de glosas da tradução em andamento.
class GlossCounter {
  final int count;
  final int max;
  const GlossCounter(this.count, this.max);

  static const zero = GlossCounter(0, 0);

  @override
  bool operator ==(Object other) =>
      other is GlossCounter && other.count == count && other.max == max;

  @override
  int get hashCode => Object.hash(count, max);
}

/// Estado do player (port de `use-player.store.ts`).
class PlayerState {
  final status = Signal(PlayerStatus.idle);
  final avatar = Signal(VLibrasAvatar.icaro);
  final gloss = Signal<String?>(null);
  final isGlossTranslated = Signal(false);
  final speed = Signal<double>(1);
  final progress = Signal(0);
  final isLoaded = Signal(false);
  final isMounted = Signal(true);
  final isPlayingWelcome = Signal(true);
  final isWelcomeFinished = Signal(false);
  final showSubtitles = Signal(true);
  final countGloss = Signal(GlossCounter.zero);
  final region = Signal(regions.first);
  final emotion = Signal(Emotion.normal);
  final isBroken = Signal(false);

  /// URL-base de sinais atualmente configurada no Unity.
  String baseUrl = '';
  String personalizationUrl = '';

  List<Signal<Object?>> get _all => [
        status,
        avatar,
        gloss,
        isGlossTranslated,
        speed,
        progress,
        isLoaded,
        isMounted,
        isPlayingWelcome,
        isWelcomeFinished,
        showSubtitles,
        countGloss,
        region,
        emotion,
        isBroken,
      ];

  /// Volta aos valores iniciais preservando o avatar (`reset` do original),
  /// usado quando o player é desmontado por inatividade.
  void reset() {
    status.value = PlayerStatus.idle;
    gloss.value = null;
    isGlossTranslated.value = false;
    progress.value = 0;
    isLoaded.value = false;
    isPlayingWelcome.value = true;
    isWelcomeFinished.value = false;
    countGloss.value = GlossCounter.zero;
    region.value = regions.first;
    emotion.value = Emotion.normal;
    isBroken.value = false;
  }

  void dispose() {
    for (final s in _all) {
      s.dispose();
    }
  }
}

/// Ações sobre o player (port de `src/player/actions/index.ts`) e reação
/// aos eventos do Unity (`src/player/providers/events.tsx`).
///
/// Não conhece o DOM: os comandos saem por [send]; quem entrega ao iframe é
/// a camada web.
class PlayerController {
  final PlayerState state;
  final VLibrasConfig config;
  final void Function(UnityCommand command) send;
  final PersistedSlot? _slot;
  final Random _random;

  /// Chamado a cada `play`/`playStatic` (o widget volta à tela principal).
  void Function(String gloss)? onPlay;

  /// Chamado quando o Unity avisa que carregou.
  void Function()? onLoaded;

  /// Atraso entre o carregamento e as boas-vindas (500 ms no original).
  final Duration welcomeDelay;

  Timer? _welcomeTimer;
  bool _disposed = false;

  PlayerController({
    required this.state,
    required this.config,
    required this.send,
    PersistedSlot? slot,
    Random? random,
    this.welcomeDelay = const Duration(milliseconds: 500),
  })  : _slot = slot,
        _random = random ?? Random() {
    _restore();
  }

  void _restore() {
    final saved = _slot?.read() ?? const {};
    final speed = saved['speed'];
    if (speed is num && playerSpeeds.contains(speed.toDouble())) {
      state.speed.value = speed.toDouble();
    }
    final subtitles = saved['showSubtitles'];
    if (subtitles is bool) state.showSubtitles.value = subtitles;
    final avatar = VLibrasAvatar.tryParse(saved['avatar'] as String?);
    if (avatar != null) state.avatar.value = avatar;
  }

  void _persist() {
    _slot?.write({
      'speed': state.speed.value,
      'showSubtitles': state.showSubtitles.value,
      'avatar': state.avatar.value.id,
    });
  }

  void _send(String object, String method, [Object? params]) {
    if (_disposed) return;
    send(UnityCommand(object, method, params));
  }

  void _finishWelcome() {
    state.isPlayingWelcome.value = false;
    state.isWelcomeFinished.value = true;
  }

  /// Configura URLs no Unity.
  void setConfig({String? baseUrl, String? personalizationUrl}) {
    if ((baseUrl == null || baseUrl.isEmpty) &&
        (personalizationUrl == null || personalizationUrl.isEmpty)) {
      return;
    }
    if (baseUrl != null && baseUrl.isNotEmpty) {
      _send(UnityObjects.player, UnityMethods.setBaseUrl, baseUrl);
      state.baseUrl = baseUrl;
    }
    if (personalizationUrl != null && personalizationUrl.isNotEmpty) {
      _send(UnityObjects.customization, UnityMethods.setPersonalization,
          personalizationUrl);
      state.personalizationUrl = personalizationUrl;
    }
  }

  /// Reproduz uma glosa; sem glosa, retoma a reprodução pausada.
  void play([String? gloss]) {
    if (gloss == null || gloss.isEmpty) {
      _send(UnityObjects.player, UnityMethods.setPauseState, 0);
      return;
    }
    _send(UnityObjects.player, UnityMethods.play, gloss);
    state.gloss.value = gloss;
    onPlay?.call(gloss);
    if (!state.isWelcomeFinished.value) _finishWelcome();
  }

  void playWelcome() {
    _send(UnityObjects.player, UnityMethods.playWelcome);
    _send(UnityObjects.player, UnityMethods.setSubtitlesState,
        state.showSubtitles.value ? 1 : 0);
    state.isPlayingWelcome.value = true;
  }

  /// Reproduz uma glosa fixa da interface a partir dos sinais estáticos.
  ///
  /// Diferença: o original voltava para a URL-base sem região depois da
  /// reprodução; aqui volta para a URL que estava ativa (a da região).
  void playStatic(String gloss, {String? staticUrl}) {
    final previous = state.baseUrl.isNotEmpty
        ? state.baseUrl
        : config.endpoints.dictionary.toString();
    final url = staticUrl ??
        config.endpoints
            .dictionaryStaticForRegion(state.region.value.abbreviation)
            .toString();
    setConfig(baseUrl: url);
    if (gloss.isNotEmpty) {
      _send(UnityObjects.player, UnityMethods.play, gloss);
      onPlay?.call(gloss);
    } else {
      _send(UnityObjects.player, UnityMethods.setPauseState, 0);
    }
    setConfig(baseUrl: previous);
    if (!state.isWelcomeFinished.value) _finishWelcome();
  }

  void repeat() {
    final gloss = state.gloss.value;
    if (gloss != null && gloss.isNotEmpty) play(gloss);
  }

  void stop() => _send(UnityObjects.player, UnityMethods.stop);

  void pause() => _send(UnityObjects.player, UnityMethods.setPauseState, 1);

  void setSpeed(double speed) {
    _send(UnityObjects.player, UnityMethods.setSpeed, speed);
    state.speed.value = speed;
    _persist();
  }

  /// Troca para [avatar] ou, sem argumento, para o próximo da lista.
  void toggleAvatar([VLibrasAvatar? avatar]) {
    const list = VLibrasAvatar.values;
    final next = avatar ??
        list[(list.indexOf(state.avatar.value) + 1) % list.length];
    _send(UnityObjects.player, UnityMethods.setAvatar, next.id);
    state.avatar.value = next;
    _persist();
  }

  void toggleSubtitles([bool? show]) {
    final value = show ?? !state.showSubtitles.value;
    _send(UnityObjects.player, UnityMethods.setSubtitlesState, value ? 1 : 0);
    state.showSubtitles.value = value;
    _persist();
  }

  void setRegion(Region region) {
    setConfig(
        baseUrl: config.endpoints
            .dictionaryForRegion(region.abbreviation)
            .toString());
    state.region.value = region;
  }

  void setEmotion(Emotion emotion, [int? intensity]) {
    state.emotion.value = emotion;
    _send(UnityObjects.emotion, emotion.action, intensity ?? emotion.intensity);
  }

  void setSubtitleColor(String color, {String? outline, String? shadow}) {
    _send(UnityObjects.customization, UnityMethods.setSubtitleColor, color);
    _send(UnityObjects.customization, UnityMethods.setSubtitleOutlineColor,
        outline ?? color);
    _send(UnityObjects.customization, UnityMethods.setSubtitleShadowColor,
        shadow ?? color);
  }

  /// Aplica um evento vindo do iframe.
  void handleEvent(PlayerEvent event) {
    if (_disposed) return;
    switch (event) {
      case WelcomeFinishedEvent(:final finished):
        if (state.isWelcomeFinished.value) return;
        state.isPlayingWelcome.value = !finished;
        state.isWelcomeFinished.value = finished;
        if (finished) {
          state.countGloss.value = GlossCounter.zero;
          toggleSubtitles(state.showSubtitles.value);
        }
      case PlayerLoadedEvent():
        state.isLoaded.value = true;
        _onPlayerLoaded();
        onLoaded?.call();
      case PlayerProgressEvent(:final percent):
        state.progress.value = percent;
      case PlayingStateEvent(
          :final isPlaying,
          :final isPaused,
          :final isLoading
        ):
        if (isPaused) {
          state.status.value = PlayerStatus.paused;
        } else if (isPlaying) {
          state.status.value = PlayerStatus.playing;
        } else if (!isLoading) {
          state.status.value = PlayerStatus.idle;
        }
      case GlossCounterEvent(:final count, :final max):
        state.countGloss.value = GlossCounter(count, max);
      case PlayerErrorEvent():
        state.isBroken.value = true;
      case AvatarReportedEvent():
        break;
    }
  }

  /// Port de `playerOptions.onLoaded` (`content/player-options.ts`).
  void _onPlayerLoaded() {
    VLibrasAvatar? chosen = config.avatar;
    if (config.randomAvatar) {
      chosen =
          VLibrasAvatar.values[_random.nextInt(VLibrasAvatar.values.length)];
    }
    setConfig(
      baseUrl: config.endpoints.dictionary.toString(),
      personalizationUrl: config.personalizationUrl,
    );
    setSpeed(state.speed.value);

    _welcomeTimer?.cancel();
    _welcomeTimer = Timer(welcomeDelay, () {
      if (_disposed) return;
      toggleAvatar(chosen ?? state.avatar.value);
      if (config.playWelcome) {
        playWelcome();
      } else {
        _finishWelcome();
      }
    });
  }

  void dispose() {
    _disposed = true;
    _welcomeTimer?.cancel();
    onPlay = null;
    onLoaded = null;
  }
}
