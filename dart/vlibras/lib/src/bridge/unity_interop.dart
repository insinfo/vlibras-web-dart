// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// **Único ponto de interop JS do pacote.**
///
/// Declara o `UnityLoader` (script `unity-loader.js` do build Unity 2018
/// WebGL), a instância do jogo e os ganchos globais que o código Unity
/// (`.jslib`) chama em `window`. Só é usado pela ponte que roda dentro do
/// iframe do player; o widget em si conversa com o player apenas por
/// `postMessage`, com tipos do `package:web`.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Global `UnityLoader`, definido por `unity-loader.js`.
@JS('UnityLoader')
external UnityLoader? get unityLoader;

extension type UnityLoader._(JSObject _) implements JSObject {
  /// `UnityLoader.instantiate(container, manifestUrl, options)`.
  external UnityGameInstance instantiate(
      String containerId, String manifestUrl, UnityInstantiateOptions options);

  @JS('SystemInfo')
  external UnitySystemInfo get systemInfo;
}

extension type UnitySystemInfo._(JSObject _) implements JSObject {
  /// O loader do Unity 2018 guarda aqui a versão do WebGL (0, 1 ou 2), não
  /// um booleano; versões antigas usavam `true`/`false`.
  @JS('hasWebGL')
  external JSAny? get _hasWebGL;

  bool get hasWebGL {
    final v = _hasWebGL;
    if (v == null) return false;
    if (v.isA<JSBoolean>()) return (v as JSBoolean).toDart;
    if (v.isA<JSNumber>()) return (v as JSNumber).toDartDouble > 0;
    return false;
  }
}

extension type UnityInstantiateOptions._(JSObject _) implements JSObject {
  external factory UnityInstantiateOptions({
    JSFunction onProgress,
    JSFunction compatibilityCheck,
  });
}

extension type UnityGameInstance._(JSObject _) implements JSObject {
  @JS('SendMessage')
  external void sendMessage(String objectName, String methodName,
      [JSAny? value]);

  @JS('SetFullscreen')
  external void setFullscreen(JSAny? mode);

  @JS('Module')
  external UnityModule? get module;
}

extension type UnityModule._(JSObject _) implements JSObject {
  external void pauseMainLoop();
  external void resumeMainLoop();
}

/// `window.parent.postMessage(message, targetOrigin)` sem trazer a janela
/// pai para o Dart: ela é de outro realm e falha na checagem de tipo de
/// `JSObject` do dart2js (`window.parent` tipado como `Window?`).
@JS('parent.postMessage')
external void _parentPostMessage(JSAny? message, JSString targetOrigin);

void postToParent(JSAny? message, String targetOrigin) =>
    _parentPostMessage(message, targetOrigin.toJS);

/// Cria as opções do `instantiate` a partir de funções Dart.
UnityInstantiateOptions unityOptions({
  required void Function(double progress) onProgress,
  required void Function(void Function() accept, void Function() deny)
      compatibilityCheck,
}) {
  return UnityInstantiateOptions(
    onProgress: ((JSAny? _, JSNumber progress) =>
        onProgress(progress.toDartDouble)).toJS,
    compatibilityCheck: ((JSAny? _, JSFunction accept, JSFunction deny) {
      compatibilityCheck(
        () => accept.callAsFunction(),
        () => deny.callAsFunction(),
      );
    }).toJS,
  );
}

/// Envia `SendMessage` omitindo o parâmetro quando não há valor (o Unity
/// diferencia `undefined` de `null`).
void unitySendMessage(
    UnityGameInstance game, String object, String method, Object? params) {
  if (params == null) {
    game.sendMessage(object, method);
  } else if (params is num) {
    game.sendMessage(object, method, params.toJS);
  } else {
    game.sendMessage(object, method, '$params'.toJS);
  }
}

/// Publica em `window` uma função chamada pelo código Unity com argumentos
/// variáveis (`onPlayingStateChange(...data)` etc.). Os argumentos chegam
/// como lista de valores Dart.
void exposeUnityCallback(String name, void Function(List<Object?> args) fn) {
  // Até cinco argumentos: o maior uso (`onPlayingStateChange`) manda cinco.
  globalContext.setProperty(
    name.toJS,
    ([JSAny? a, JSAny? b, JSAny? c, JSAny? d, JSAny? e]) {
      final args = <JSAny?>[a, b, c, d, e];
      while (args.isNotEmpty && args.last == null) {
        args.removeLast();
      }
      fn(args.map((v) => v?.dartify()).toList());
    }.toJS,
  );
}

/// Corrige o `clearColor` do WebGL para fundo transparente
/// (mesmo remendo de `src/player/unity/index.js`): com alfa zero o Unity
/// limpava com cor + alfa 0, o que em alfa pré-multiplicado deixa halo.
void patchWebGlClearColor() {
  for (final name in ['WebGLRenderingContext', 'WebGL2RenderingContext']) {
    final ctor = globalContext.getProperty<JSObject?>(name.toJS);
    if (ctor == null) continue;
    final proto = ctor.getProperty<JSObject>('prototype'.toJS);
    final original = proto.getProperty<JSFunction>('clearColor'.toJS);
    proto.setProperty(
      'clearColor'.toJS,
      ((JSObject self, JSNumber r, JSNumber g, JSNumber b, JSNumber a) {
        if (a.toDartDouble == 0) {
          original.callAsFunction(self, 0.toJS, 0.toJS, 0.toJS, 0.toJS);
        } else {
          original.callAsFunction(self, r, g, b, a);
        }
      }).toJSCaptureThis,
    );
  }
}
