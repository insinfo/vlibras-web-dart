// Exemplo do pacote vlibras: widget com exclusão de conteúdo sigiloso,
// gancho beforeTranslate e eventos.
//
// Compile a partir de dart/vlibras:
//   dart compile js -O2 -o example/web/main.dart.js example/web/main.dart
// e sirva a pasta example/web por HTTP.

import 'dart:js_interop';

import 'package:vlibras/vlibras.dart';
import 'package:web/web.dart' as web;

void main() {
  // `?assets=` permite apontar para uma cópia local dos assets
  // (dart run tool/build_assets.dart) em vez de https://vlibras.gov.br/app/.
  final params = Uri.base.queryParameters;
  final assets = params['assets'];

  final vlibras = VLibras(
    config: VLibrasConfig(
      assetsUrl: assets == null ? null : Uri.base.resolve(assets),
      // Nada é gravado no localStorage e o painel não reabre sozinho.
      persistence: const VLibrasPersistence.none(),
      exclusion: const VLibrasExclusion(
        selectors: ['[data-sigiloso]', '.cpf'],
      ),
      beforeTranslate: (text) {
        // Mascara sequências de 11 dígitos (CPF) antes de enviar.
        return text.replaceAll(RegExp(r'\d{3}\.?\d{3}\.?\d{3}-?\d{2}'), 'CPF');
      },
    ),
    // Predicado extra: nada dentro de formulários é lido.
    excludeElement: (element) => element.closest('form') != null,
  );

  final log = web.document.querySelector('#log');
  void write(String line) {
    final item = web.document.createElement('li')..textContent = line;
    log?.append(item);
  }

  vlibras.events.listen((event) => write(event.toString()));
  vlibras.init();

  web.document
      .querySelector('#btn-open')
      ?.addEventListener('click', ((web.Event _) => vlibras.open()).toJS);
  web.document.querySelector('#btn-dispose')?.addEventListener(
      'click',
      ((web.Event _) {
        vlibras.dispose();
        write('dispose() concluído');
      }).toJS);
}
