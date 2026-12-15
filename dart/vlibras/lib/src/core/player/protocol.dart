// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Protocolo de mensagens entre o widget e a página do player (iframe).
///
/// É o mesmo de `src/player/unity/index.js`, de modo que o widget Dart
/// funciona tanto com a ponte Dart (`web/unity/`) quanto com o player
/// oficial hospedado em `vlibras.gov.br/app/unity/`.
library;

/// Objetos do Unity que recebem `SendMessage`.
abstract final class UnityObjects {
  static const player = 'PlayerManager';
  static const emotion = 'EmotionBridge';
  static const customization = 'CustomizationBridge';
}

/// Métodos do Unity (`src/player/constants/unity.ts`).
abstract final class UnityMethods {
  static const playWelcome = 'playWellcome';
  static const play = 'playNow';
  static const stop = 'stopAll';
  static const repeat = 'repeat';
  static const setSpeed = 'setSlider';
  static const setAvatar = 'Change';
  static const setPauseState = 'setPauseState';
  static const setBaseUrl = 'setBaseUrl';
  static const setPersonalization = 'setURL';
  static const setSubtitlesState = 'setSubtitlesState';
  static const setSubtitleColor = 'SetSubtitleColor';
  static const setSubtitleOutlineColor = 'SetSubtitleOutlineColor';
  static const setSubtitleShadowColor = 'SetSubtitleShadowColor';

  static const applyDefaultEmotion = 'ApplyDefaultEmotion';
  static const applyHappyEmotion = 'ApplyHappyEmotion';
  static const applySadEmotion = 'ApplySadEmotion';
  static const applyAngryEmotion = 'ApplyAngryEmotion';
  static const applyDisgustEmotion = 'ApplyDisgustEmotion';
  static const applyFearEmotion = 'ApplyFearEmotion';
  static const applySurpriseEmotion = 'ApplySurpriseEmotion';
  static const applyUpsetEmotion = 'ApplyUpsetEmotion';
}

/// Nomes dos eventos enviados pelo player.
abstract final class UnityEvents {
  static const onLoadPlayer = 'on_load_player';
  static const onPlayingStateChange = 'on_playing_state_change';
  static const counterGloss = 'counter_gloss';
  static const updateProgress = 'update_progress';
  static const getAvatar = 'get_avatar';
  static const finishWelcome = 'finish_welcome';
  static const onError = 'on_error';
}

/// Tipos de mensagem do envelope.
abstract final class MessageTypes {
  /// Widget → player: `{type, object, method, params}`.
  static const unity = 'unity';

  /// Player → widget: `{type, event, data}`.
  static const unityEvent = 'unity_event';

  /// Widget → player (extensão deste port): `{type, action: pause|resume}`.
  /// Pausa o laço principal do Unity com o painel fechado. A ponte oficial
  /// ignora o tipo; só a ponte Dart o atende.
  static const mainLoop = 'vlibras_main_loop';
}

/// Comando para o Unity.
class UnityCommand {
  final String object;
  final String method;
  final Object? params;
  const UnityCommand(this.object, this.method, [this.params]);

  Map<String, Object?> toMessage() => {
        'type': MessageTypes.unity,
        'object': object,
        'method': method,
        if (params != null) 'params': params,
      };

  @override
  String toString() => 'UnityCommand($object.$method, $params)';

  @override
  bool operator ==(Object other) =>
      other is UnityCommand &&
      other.object == object &&
      other.method == method &&
      other.params == params;

  @override
  int get hashCode => Object.hash(object, method, params);
}

/// Evento recebido do player, já interpretado.
sealed class PlayerEvent {
  const PlayerEvent();

  /// Interpreta o `data` de um `MessageEvent`. Devolve `null` para mensagens
  /// que não são do protocolo.
  static PlayerEvent? parse(Object? message) {
    if (message is! Map) return null;
    if (message['type'] != MessageTypes.unityEvent) return null;
    final event = message['event'];
    final data = message['data'];
    switch (event) {
      case UnityEvents.onLoadPlayer:
        return const PlayerLoadedEvent();
      case UnityEvents.updateProgress:
        final p = data is num ? data.toDouble() : double.tryParse('$data');
        if (p == null || p.isNaN) return null;
        return PlayerProgressEvent((p * 100).round());
      case UnityEvents.onPlayingStateChange:
        final states = data is List ? data.map((e) => '$e').toList() : null;
        if (states == null) return null;
        return PlayingStateEvent.fromStates(states);
      case UnityEvents.counterGloss:
        if (data is! List || data.length < 2) return null;
        final count = _toInt(data[0]);
        final max = _toInt(data[1]);
        if (count == null || max == null) return null;
        return GlossCounterEvent(count, max);
      case UnityEvents.finishWelcome:
        return WelcomeFinishedEvent('$data' == 'True');
      case UnityEvents.getAvatar:
        return AvatarReportedEvent('$data');
      case UnityEvents.onError:
        return PlayerErrorEvent('$data');
    }
    return null;
  }

  static int? _toInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
}

final class PlayerLoadedEvent extends PlayerEvent {
  const PlayerLoadedEvent();
}

/// Progresso do carregamento, de 0 a 100.
final class PlayerProgressEvent extends PlayerEvent {
  final int percent;
  const PlayerProgressEvent(this.percent);
}

/// Port de `playingStatesToBoolean` (`src/player/utils/index.ts`).
final class PlayingStateEvent extends PlayerEvent {
  final bool isPlaying;
  final bool isPaused;
  final bool isPlayingIntervalAnimation;
  final bool isLoading;
  final bool isRepeatable;

  const PlayingStateEvent({
    required this.isPlaying,
    required this.isPaused,
    required this.isPlayingIntervalAnimation,
    required this.isLoading,
    required this.isRepeatable,
  });

  factory PlayingStateEvent.fromStates(List<String> states) {
    bool at(int i) => i < states.length && states[i] == 'True';
    return PlayingStateEvent(
      isPlaying: at(0),
      isPaused: at(1),
      isPlayingIntervalAnimation: at(2),
      isLoading: at(3),
      isRepeatable: at(4),
    );
  }
}

final class GlossCounterEvent extends PlayerEvent {
  final int count;
  final int max;
  const GlossCounterEvent(this.count, this.max);
}

final class WelcomeFinishedEvent extends PlayerEvent {
  final bool finished;
  const WelcomeFinishedEvent(this.finished);
}

final class AvatarReportedEvent extends PlayerEvent {
  final String avatar;
  const AvatarReportedEvent(this.avatar);
}

final class PlayerErrorEvent extends PlayerEvent {
  final String reason;
  const PlayerErrorEvent(this.reason);
}

/// Espera exponencial limitada (`getBackoff`).
Duration backoff(int attempt, Duration base, Duration max) {
  final ms = base.inMilliseconds * (1 << attempt.clamp(0, 20));
  return Duration(
      milliseconds: ms > max.inMilliseconds ? max.inMilliseconds : ms);
}
