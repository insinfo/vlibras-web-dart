// Prova manual do pacote vlibras num Chrome real. Fora do CI: chama o
// tradutor de verdade, uma única vez, com a frase inócua "Olá, bom dia".
//
// Pré-requisitos (a partir de dart/vlibras):
//   dart compile js -O2 -o example/web/main.dart.js example/web/main.dart
//   dart run tool/build_assets.dart --out example/web/vlibras
//   python -m http.server 8765 --bind 127.0.0.1 --directory example/web
//
// Uso (a partir de dart/vlibras/tool/browser_proof):
//   dart run bin/proof.dart --out <pasta dos logs e da captura>
//     [--url http://127.0.0.1:8765/index.html?assets=vlibras/]
//     [--chrome "C:/Program Files/Google/Chrome/Application/chrome.exe"]
//     [--headful]

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:puppeteer/puppeteer.dart';

late IOSink _log;
final _requests = <Map<String, Object?>>[];
var _failures = 0;

void say(String line) {
  final stamp = DateTime.now().toIso8601String().substring(11, 23);
  final text = '[$stamp] $line';
  stdout.writeln(text);
  _log.writeln(text);
}

void check(bool ok, String what) {
  if (!ok) _failures++;
  say('${ok ? 'OK   ' : 'FALHA'} $what');
}

String? arg(List<String> args, String name) {
  final i = args.indexOf('--$name');
  return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
}

Iterable<Map<String, Object?>> translateRequests() => _requests.where(
    (r) => r['method'] == 'POST' && '${r['url']}'.contains('/translate'));

Future<void> waitFor(
    bool Function() condition, Duration timeout, String what) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('esperando: $what', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

Future<String> eventLog(Page page) async =>
    (await page
        .evaluate<String>('() => document.querySelector("#log").innerText')) ??
    '';

Future<void> main(List<String> args) async {
  final out = Directory(arg(args, 'out') ?? Directory.systemTemp.path);
  out.createSync(recursive: true);
  final url =
      arg(args, 'url') ?? 'http://127.0.0.1:8765/index.html?assets=vlibras/';
  final chrome = arg(args, 'chrome') ??
      r'C:\Program Files\Google\Chrome\Application\chrome.exe';
  final logFile = File('${out.path}/vlibras_browser_proof.log');
  _log = logFile.openWrite();

  final browser = await puppeteer.launch(
    executablePath: chrome,
    headless: !args.contains('--headful'),
    defaultViewport: const DeviceViewport(width: 1280, height: 900),
    args: [
      '--use-angle=swiftshader',
      '--enable-unsafe-swiftshader',
      '--ignore-gpu-blocklist',
      '--autoplay-policy=no-user-gesture-required',
    ],
  );
  try {
    final page = await browser.newPage();
    page.onRequest.listen((r) {
      _requests.add({
        'method': r.method,
        'url': r.url,
        'postData': r.postData,
        'at': DateTime.now().toIso8601String(),
      });
    });
    page.onConsole.listen((m) => _log.writeln('[console] ${m.text}'));

    say('abrindo $url');
    await page.goto(url, wait: Until.networkIdle);

    check(
        await page.evaluate<bool>(
                '() => !!document.querySelector("#vlibras-access-wrapper")') ==
            true,
        'botão de acesso montado pelo init()');
    check(
        await page.evaluate<bool>(
                '() => !document.querySelector("#vlibras-app-root")') ==
            true,
        'painel ainda não montado antes do clique');

    say('clicando no botão de acesso');
    await page
        .evaluate('() => document.querySelector("#vlibras-access-wrapper")'
            '.shadowRoot.querySelector("#vlibras-button").click()');
    check(
        await page.evaluate<bool>(
                '() => !!document.querySelector("#vlibras-app-root")') ==
            true,
        'widget abriu (#vlibras-app-root montado)');

    say('esperando o player Unity carregar (pode levar mais de um minuto)');
    final loadStart = DateTime.now();
    final end = loadStart.add(const Duration(minutes: 4));
    while (!(await eventLog(page)).contains('VLibrasPlayerLoaded')) {
      if (DateTime.now().isAfter(end)) {
        throw TimeoutException('o player não carregou');
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    check(true,
        'player Unity carregou em ${DateTime.now().difference(loadStart).inSeconds} s');

    // Registra os comandos que chegam ao iframe do player. O iframe é da
    // mesma origem: o ouvinte é instalado pela página principal, no
    // contentWindow dele, e guarda tudo em window.__vlibrasCommands.
    await page.evaluate('''() => {
      window.__vlibrasCommands = [];
      const frame = document.querySelector('#vlibras-app-root')
          .shadowRoot.querySelector('iframe');
      frame.contentWindow.addEventListener('message', (e) => {
        if (e.data && e.data.type === 'unity') {
          window.__vlibrasCommands.push(JSON.parse(JSON.stringify(e.data)));
        }
      });
    }''');

    // A boas-vindas ainda pode estar tocando; espera um pouco.
    await Future<void>.delayed(const Duration(seconds: 3));

    say('clicando nos elementos excluídos');
    final before = translateRequests().length;
    for (final id in ['texto-ignorado', 'texto-seletor']) {
      await page.evaluate('() => document.getElementById("$id").click()');
    }
    await page.evaluate('() => document.querySelector("form input").click()');
    await Future<void>.delayed(const Duration(seconds: 3));
    check(translateRequests().length == before,
        'nenhuma requisição ao tradutor para vlibras-ignore, seletor e predicado');
    final secrets = ['nunca é enviado', 'Dado excluído', 'segredo'];
    final leaked = _requests.where((r) =>
        secrets.any((s) => '${r['url']} ${r['postData'] ?? ''}'.contains(s)));
    check(
        leaked.isEmpty, 'nenhum texto excluído em URL ou corpo de requisição');
    final log1 = await eventLog(page);
    check(
        'VLibrasTranslationBlocked(excludedElement'.allMatches(log1).length >=
            3,
        'eventos de bloqueio emitidos para os três cliques');

    say('clicando em "Olá, bom dia..."');
    await page
        .evaluate('() => document.getElementById("texto-publico").click()');
    await waitFor(() => translateRequests().length > before,
        const Duration(seconds: 20), 'requisição ao tradutor');
    final request = translateRequests().last;
    say('requisição: ${request['method']} ${request['url']} '
        'corpo=${request['postData']}');
    check('${request['postData']}'.contains('Olá, bom dia'),
        'corpo enviado ao tradutor contém o texto público');

    final glossStart = DateTime.now();
    String gloss = '';
    while (gloss.isEmpty) {
      final log = await eventLog(page);
      final m = RegExp(r'VLibrasTranslationCompleted\(textCapture: (.+)\)')
          .firstMatch(log);
      if (m != null) gloss = m.group(1)!;
      if (DateTime.now().difference(glossStart).inSeconds > 20) {
        throw TimeoutException('o tradutor não respondeu');
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    say('glosa devolvida pelo tradutor: $gloss');
    final commands = await page
        .evaluate<List<dynamic>>('() => window.__vlibrasCommands || []');
    final plays = (commands ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .where((c) => c['method'] == 'playNow')
        .map((c) => c['params'])
        .toList();
    say('comandos playNow recebidos pelo player: $plays');
    check(plays.contains(gloss), 'avatar recebeu a glosa ($gloss)');

    // O player baixa os sinais da glosa do servidor do dicionário.
    await Future<void>.delayed(const Duration(seconds: 6));
    final bundles = _requests
        .where((r) => '${r['url']}'.contains('dicionario2.vlibras.gov.br'))
        .map((r) => r['url'])
        .toList();
    say('pedidos ao dicionário depois da glosa: ${bundles.length}');
    final shot = '${out.path}/vlibras_avatar.png';
    await File(shot).writeAsBytes(await page.screenshot());
    say('captura do avatar: $shot');

    final iframesBefore = await page.evaluate<int>('''() =>
        document.querySelector('#vlibras-app-root').shadowRoot
            .querySelectorAll('iframe').length''');
    check(iframesBefore == 1, 'iframe do player presente antes do dispose');
    say('chamando dispose()');
    await page.evaluate('() => document.getElementById("btn-dispose").click()');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final leftovers = await page.evaluate<Map<dynamic, dynamic>>('''() => ({
      root: document.querySelectorAll('#vlibras-app-root').length,
      wrapper: document.querySelectorAll('#vlibras-access-wrapper').length,
      iframes: document.querySelectorAll('iframe').length +
          [...document.querySelectorAll('*')].filter(e => e.shadowRoot)
              .reduce((n, e) => n + e.shadowRoot.querySelectorAll('iframe').length, 0),
      styles: document.querySelectorAll('style[data-vlibras]').length,
      scripts: [...document.scripts].map(s => s.src).filter(s => !s.endsWith('main.dart.js')).length,
      captureClasses: document.querySelectorAll('.vlibras--hover, .vlibras--active').length,
      bodyAttr: document.body.hasAttribute('data-vlibras-expanded'),
      htmlAttr: document.documentElement.hasAttribute('data-vlibras-status'),
    })''');
    say('restos depois do dispose: $leftovers');
    check(
        leftovers != null &&
            leftovers['root'] == 0 &&
            leftovers['wrapper'] == 0 &&
            leftovers['iframes'] == 0 &&
            leftovers['styles'] == 0 &&
            leftovers['scripts'] == 0 &&
            leftovers['captureClasses'] == 0 &&
            leftovers['bodyAttr'] == false &&
            leftovers['htmlAttr'] == false,
        'dispose removeu nós, iframe, estilos e atributos');
    final afterDispose = _requests.length;
    await page
        .evaluate('() => document.getElementById("texto-publico").click()');
    await Future<void>.delayed(const Duration(seconds: 2));
    check(_requests.length == afterDispose,
        'nenhuma requisição depois do dispose');
  } catch (e, s) {
    _failures++;
    say('ERRO: $e\n$s');
  } finally {
    await browser.close();
    File('${out.path}/vlibras_browser_requests.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(_requests));
    say(_failures == 0 ? 'PROVA CONCLUÍDA SEM FALHAS' : '$_failures falha(s)');
    await _log.close();
  }
  exit(_failures == 0 ? 0 : 1);
}
