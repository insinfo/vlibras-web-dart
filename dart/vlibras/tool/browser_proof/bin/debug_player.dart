// Abre só a página do player e imprime erros com pilha (diagnóstico).
import 'dart:io';

import 'package:puppeteer/puppeteer.dart';

Future<void> main(List<String> args) async {
  final browser = await puppeteer.launch(
    executablePath: r'C:\Program Files\Google\Chrome\Application\chrome.exe',
    args: [
      '--use-angle=swiftshader',
      '--enable-unsafe-swiftshader',
      '--ignore-gpu-blocklist'
    ],
  );
  final page = await browser.newPage();
  page.onConsole.listen((m) => print('[console] ${m.type} ${m.text}'));
  page.onError.listen((e) => print('[pageerror] $e'));
  page.onRequestFailed.listen((r) => print('[failed] ${r.url}'));
  await page.evaluateOnNewDocument('''() => {
    window.addEventListener('error', (e) => console.log('ERR', e.message, e.filename, e.lineno, e.colno, e.error && e.error.stack, String(e.error)), true);
    const t0 = Date.now();
    window.addEventListener('message', (e) => { if (e.data && e.data.type === 'unity_event') console.log('EVT', Date.now() - t0, e.data.event, JSON.stringify(e.data.data)); });
    window.addEventListener('unhandledrejection', (e) => console.log('REJ', String(e.reason), e.reason && e.reason.stack));
  }''');
  await page.goto(
      args.isEmpty
          ? 'http://127.0.0.1:8765/vlibras/unity/index.html?v=7.12.3'
          : args.first,
      wait: Until.domContentLoaded);
  if (args.isNotEmpty) {
    await Future<void>.delayed(const Duration(seconds: 2));
    await page
        .evaluate('() => document.querySelector("#vlibras-access-wrapper")'
            '.shadowRoot.querySelector("#vlibras-button").click()');
  }
  await Future<void>.delayed(const Duration(seconds: 40));
  print(
      'webgl: ${await page.evaluate<bool>("() => !!document.createElement('canvas').getContext('webgl')")}');
  await browser.close();
  exit(0);
}
