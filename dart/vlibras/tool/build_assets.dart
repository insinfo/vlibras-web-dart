// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Monta a pasta de self-host usada como `VLibrasConfig.assetsUrl`.
///
/// ```
/// dart run tool/build_assets.dart [--out build/vlibras] [--upstream ../..]
///                                 [--version 7.12.3] [--allowed-origins https://portal]
/// ```
///
/// Resultado:
/// ```
/// build/vlibras/
///   assets/              (ícones, imagens e fontes de public/assets)
///   unity/index.html     (web/unity/index.html com a versão aplicada)
///   unity/vlibras_player_bridge.js   (ponte Dart compilada com dart2js)
///   unity/unity-loader.js + *.unityweb (build Unity de public/unity)
///   unity/playerweb.json (manifesto com ?v= nos binários)
/// ```
library;

import 'dart:io';

void main(List<String> args) async {
  String opt(String name, String fallback) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final packageRoot = File.fromUri(Platform.script).parent.parent;
  final out = Directory(opt('out', '${packageRoot.path}/build/vlibras'));
  final upstream = Directory(opt('upstream', '${packageRoot.path}/../..'));
  final version = opt('version', '7.12.3');
  final origins = opt('allowed-origins', '');

  final publicDir = Directory('${upstream.path}/public');
  final manifest = File('${upstream.path}/src/player/unity/playerweb.json');
  if (!publicDir.existsSync() || !manifest.existsSync()) {
    stderr.writeln('Não encontrei public/ e src/player/unity/playerweb.json em '
        '${upstream.path}. Use --upstream <raiz do vlibras-web-browsers>.');
    exitCode = 2;
    return;
  }

  final unityOut = Directory('${out.path}/unity')..createSync(recursive: true);

  stdout.writeln('Copiando assets...');
  _copyDir(
      Directory('${publicDir.path}/assets'), Directory('${out.path}/assets'));

  stdout.writeln('Copiando build Unity...');
  for (final f in Directory('${publicDir.path}/unity').listSync()) {
    if (f is! File) continue;
    final name = f.uri.pathSegments.last;
    if (name == 'index.html') continue;
    f.copySync('${unityOut.path}/$name');
  }

  // Mesma transformação de `versionUnityManifest` (vite.config.utils.ts).
  final versioned = manifest.readAsStringSync().replaceAllMapped(
      RegExp(r'("(?:dataUrl|wasmCodeUrl|wasmFrameworkUrl)"\s*:\s*")([^"]+)(")'),
      (m) => '${m[1]}${m[2]}?v=$version${m[3]}');
  File('${unityOut.path}/playerweb.json').writeAsStringSync(versioned);

  final html = File('${packageRoot.path}/web/unity/index.html')
      .readAsStringSync()
      .replaceAll('__APP_VERSION__', version)
      .replaceFirst('name="vlibras-allowed-origins" content=""',
          'name="vlibras-allowed-origins" content="$origins"');
  File('${unityOut.path}/index.html').writeAsStringSync(html);

  stdout.writeln('Compilando a ponte do player (dart2js)...');
  final result = await Process.run(
    Platform.resolvedExecutable,
    [
      'compile',
      'js',
      '-O2',
      '--no-source-maps',
      '-o',
      '${unityOut.path}/vlibras_player_bridge.js',
      '${packageRoot.path}/web/unity/vlibras_player_bridge.dart',
    ],
    workingDirectory: packageRoot.path,
  );
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  for (final junk in ['vlibras_player_bridge.js.deps']) {
    final f = File('${unityOut.path}/$junk');
    if (f.existsSync()) f.deleteSync();
  }
  if (result.exitCode != 0) {
    exitCode = result.exitCode;
    return;
  }
  stdout.writeln('Pronto: ${out.absolute.path}');
}

void _copyDir(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final entity in from.listSync(recursive: true)) {
    final rel = entity.path.substring(from.path.length + 1);
    if (entity is Directory) {
      Directory('${to.path}/$rel').createSync(recursive: true);
    } else if (entity is File) {
      File('${to.path}/$rel').parent.createSync(recursive: true);
      entity.copySync('${to.path}/$rel');
    }
  }
}
