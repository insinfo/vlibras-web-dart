@TestOn('vm')
library;

import 'package:test/test.dart';
import 'package:vlibras/vlibras_core.dart';

void main() {
  late List<UnityCommand> sent;
  late PlayerController controller;
  late MemoryStorage storage;

  PlayerController build({VLibrasConfig? config}) {
    final prefs = PreferenceStore(const VLibrasPersistence.localStorage(),
        fallbackStorage: storage);
    return PlayerController(
      state: PlayerState(),
      config: config ?? VLibrasConfig(),
      send: sent.add,
      slot: prefs.slot(PersistedKey.player),
      welcomeDelay: Duration.zero,
    );
  }

  setUp(() {
    sent = [];
    storage = MemoryStorage();
    controller = build();
  });

  test('play envia playNow e marca boas-vindas como concluidas', () {
    final played = <String>[];
    controller.onPlay = played.add;
    controller.play('OLÁ');
    expect(sent.single,
        const UnityCommand(UnityObjects.player, UnityMethods.play, 'OLÁ'));
    expect(controller.state.gloss.value, 'OLÁ');
    expect(controller.state.isWelcomeFinished.value, isTrue);
    expect(played, ['OLÁ']);
  });

  test('play sem glosa retoma, pause pausa', () {
    controller.play();
    controller.pause();
    expect(sent.map((c) => c.params), [0, 1]);
  });

  test('toggleAvatar percorre a lista e persiste', () {
    controller.toggleAvatar();
    expect(controller.state.avatar.value, VLibrasAvatar.hosana);
    controller.toggleAvatar(VLibrasAvatar.icaro);
    expect(sent.last.params, 'icaro');
    expect(storage.read('@vlibras/player'), contains('"avatar":"icaro"'));
  });

  test('preferencias salvas sao restauradas', () {
    storage.write('@vlibras/player',
        '{"state":{"speed":1.5,"showSubtitles":false,"avatar":"guga"},"version":1}');
    final c = build();
    expect(c.state.speed.value, 1.5);
    expect(c.state.showSubtitles.value, isFalse);
    expect(c.state.avatar.value, VLibrasAvatar.guga);
  });

  test('setRegion e playStatic usam as urls configuradas', () {
    final c = build(
        config: VLibrasConfig(
            endpoints: VLibrasEndpoints.production.copyWith(
                dictionary: Uri.parse('https://dic.local/'),
                dictionaryStatic: Uri.parse('https://static.local/'))));
    c.setRegion(Region.byAbbreviation('SP')!);
    expect(sent.last.params, 'https://dic.local/SP/');
    sent.clear();
    c.playStatic('REGIÃO');
    expect(sent.map((s) => '${s.method}=${s.params}'), [
      'setBaseUrl=https://static.local/SP/',
      'playNow=REGIÃO',
      'setBaseUrl=https://dic.local/SP/',
    ]);
  });

  test('eventos de estado de reproducao', () {
    controller.handleEvent(PlayerEvent.parse({
      'type': 'unity_event',
      'event': 'on_playing_state_change',
      'data': ['True', 'False', 'False', 'False', 'True'],
    })!);
    expect(controller.state.status.value, PlayerStatus.playing);
    controller.handleEvent(PlayingStateEvent.fromStates(
        ['True', 'True', 'False', 'False', 'False']));
    expect(controller.state.status.value, PlayerStatus.paused);
    controller.handleEvent(PlayingStateEvent.fromStates(
        ['False', 'False', 'False', 'False', 'False']));
    expect(controller.state.status.value, PlayerStatus.idle);
  });

  test('progresso e contador de glosas', () {
    controller.handleEvent(PlayerEvent.parse(
        {'type': 'unity_event', 'event': 'update_progress', 'data': 0.456})!);
    expect(controller.state.progress.value, 46);
    controller.handleEvent(PlayerEvent.parse({
      'type': 'unity_event',
      'event': 'counter_gloss',
      'data': [2, 5]
    })!);
    expect(controller.state.countGloss.value, const GlossCounter(2, 5));
  });

  test('mensagens alheias ao protocolo sao ignoradas', () {
    expect(PlayerEvent.parse('texto'), isNull);
    expect(PlayerEvent.parse({'type': 'outro'}), isNull);
    expect(PlayerEvent.parse({'type': 'unity_event', 'event': 'x'}), isNull);
  });

  test('carregamento configura urls, velocidade, avatar e boas-vindas',
      () async {
    final c = build(
        config: VLibrasConfig(
            avatar: VLibrasAvatar.guga, personalizationUrl: 'https://p.local'));
    var loaded = false;
    c.onLoaded = () => loaded = true;
    c.handleEvent(const PlayerLoadedEvent());
    expect(c.state.isLoaded.value, isTrue);
    expect(loaded, isTrue);
    await Future<void>.delayed(Duration.zero);
    final methods = sent.map((s) => s.method).toList();
    expect(methods, [
      UnityMethods.setBaseUrl,
      UnityMethods.setPersonalization,
      UnityMethods.setSpeed,
      UnityMethods.setAvatar,
      UnityMethods.playWelcome,
      UnityMethods.setSubtitlesState,
    ]);
    expect(sent[3].params, 'guga');
  });

  test('fim das boas-vindas zera o contador e reaplica legendas', () {
    controller.handleEvent(const GlossCounterEvent(3, 4));
    controller.handleEvent(const WelcomeFinishedEvent(true));
    expect(controller.state.isWelcomeFinished.value, isTrue);
    expect(controller.state.countGloss.value, GlossCounter.zero);
    expect(sent.last.method, UnityMethods.setSubtitlesState);
  });

  test('nada e enviado depois do dispose', () async {
    controller.handleEvent(const PlayerLoadedEvent());
    controller.dispose();
    sent.clear();
    controller.play('X');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(sent, isEmpty);
  });

  test('backoff exponencial limitado', () {
    expect(backoff(0, const Duration(seconds: 8), const Duration(seconds: 30)),
        const Duration(seconds: 8));
    expect(backoff(1, const Duration(seconds: 8), const Duration(seconds: 30)),
        const Duration(seconds: 16));
    expect(backoff(4, const Duration(seconds: 8), const Duration(seconds: 30)),
        const Duration(seconds: 30));
  });
}
