# vlibras

Unofficial Dart port of the [VLibras](https://www.gov.br/governodigital/pt-br/acessibilidade-e-usuario/vlibras)
web widget: it translates Brazilian Portuguese on a web page into Libras
(Brazilian Sign Language) with a 3D avatar. Pure `package:web` +
`dart:js_interop`, compiles with dart2js and dart2wasm. The documentation
below is in Portuguese, the language of the original project.

---

> **Port não oficial.** Este pacote é uma **obra derivada** do
> [VLibras Web Browsers](https://github.com/spbgovbr-vlibras/vlibras-web-browsers)
> 7.12.3, desenvolvido pelo LAViD/UFPB para o Ministério da Gestão e da
> Inovação em Serviços Públicos (MGISP), e é distribuído sob a mesma
> **GNU Lesser General Public License v3.0** ([LICENSE](LICENSE), que
> incorpora a GPL-3.0 em [COPYING](COPYING)). Não tem vínculo com o
> governo federal nem com o LAViD.
>
> **O pacote é só o cliente.** O serviço de tradução, o dicionário de
> sinais e o avatar (player Unity) pertencem ao governo federal e rodam nos
> servidores dele. Usar o pacote significa enviar texto da sua página para
> esses servidores; leia [O que é enviado](#o-que-é-enviado-para-onde-e-quando).

## Uso

```dart
import 'package:vlibras/vlibras.dart';

void main() {
  final vlibras = VLibras(
    config: VLibrasConfig(
      exclusion: const VLibrasExclusion(selectors: ['.cpf', '[data-sigiloso]']),
      beforeTranslate: (text) => text.contains('senha') ? null : text,
    ),
    excludeElement: (el) => el.closest('form') != null,
  );
  vlibras.init();                       // coloca o botão de acesso
  vlibras.onTranslationCompleted.listen((e) => print(e.gloss));
}
```

Sem `init()` nada aparece; sem `open()` (ou o clique no botão) nada é
baixado do player. O exemplo completo está em [example/](example/).

### Ciclo de vida

| Método | Efeito |
| --- | --- |
| `init()` | Monta o botão de acesso (shadow DOM) e o `<style>` de documento. Reabre o painel se a persistência disser que estava aberto. |
| `open()` / `close()` / `toggle()` | Abre e fecha o painel. A primeira abertura monta o painel e carrega o player. Fechado, o player é desmontado depois de `idleTeardown` (5 min). |
| `enable()` / `disable()` | `disable` fecha o painel, para a captura, cancela a tradução pendente e esconde o botão; nada é enviado enquanto desabilitado. |
| `translate(text)` | Devolve a glosa sem reproduzir (passa pelo `beforeTranslate`). |
| `translateAndPlay(text)` | Abre o painel, espera o player e reproduz. |
| `dispose()` | Remove painel, iframe, botão, estilos, fontes, atributos em `<html>`/`<body>`, listeners, timers e observers; fecha os streams. A instância não pode ser reusada. |

### Eventos

`events` (todos) ou os filtrados: `onOpened`, `onClosed`, `onPlayerLoaded`,
`onTranslationRequested`, `onTranslationCompleted`, `onTranslationBlocked`
(com o motivo: elemento excluído, cancelado pelo gancho, texto inválido ou
widget desabilitado; **não** carrega o texto bloqueado) e `onError`.

### Configuração (`VLibrasConfig`)

| Campo | Padrão | Observação |
| --- | --- | --- |
| `assetsUrl` | `https://vlibras.gov.br/app/` | Pasta com `assets/` e `unity/`. Use `tool/build_assets.dart` para hospedar a sua. |
| `playerUrl` | `{assetsUrl}unity/index.html` | Página do player carregada no iframe. |
| `endpoints` | `VLibrasEndpoints.production` | Há `VLibrasEndpoints.homolog` e `copyWith`. |
| `avatar`, `randomAvatar` | Ícaro | `icaro`, `hosana`, `guga`. |
| `position` | direita | `VLibrasPosition.left` ou `right`. |
| `showButton` | `true` | Sem botão, abra com `open()`. |
| `persistence` | `localStorage('@vlibras')` | `.localStorage(keyPrefix:, restoreOpenState:)`, `.custom(storage)` ou `.none()`. |
| `analytics` | **desligado** | `VLibrasAnalytics.postHog(projectToken: ...)` é opt-in. |
| `exclusion` | `vlibras-ignore` | `selectors`, `classes`, `ignoredTags`, `skipHidden`. |
| `beforeTranslate` | — | `FutureOr<String?> Function(String)`; `null` ou vazio cancela. |
| `textCapture` | `true` | Captura por clique/seleção com o painel aberto. |
| `playWelcome` | `true` | Animação de boas-vindas ao carregar. |
| `requestTimeout` | 10 s | Tempo-limite das requisições. |
| `idleTeardown` | 5 min | Tempo fechado até desmontar o player. |

## Como excluir conteúdo sigiloso

Um elemento é excluído quando **ele ou qualquer ancestral** (atravessando
shadow roots) casa com uma das regras. Texto de elemento excluído **não é
lido**: o clique nele não é capturado, um clique no pai pula a subárvore
excluída, e uma seleção que atravessa o trecho excluído envia só o resto.

1. **Classe `vlibras-ignore`** no elemento ou num contêiner.
2. **Seletores e classes**: `VLibrasExclusion(selectors: ['#ficha', '[data-cpf]'], classes: {'privado'})`.
3. **Predicado**: `VLibras(excludeElement: (el) => el.closest('form') != null)`.
   Se o predicado lançar exceção, o elemento conta como excluído.
4. **`beforeTranslate`**: última barreira, vê o texto já extraído e pode
   alterá-lo (mascarar um CPF) ou devolver `null` para cancelar. Vale
   também para o Tradutor do painel e para `translate`/`translateAndPlay`.

Também são ignorados `script`, `style`, `textarea`, `iframe`, `canvas`,
campos de formulário (exceto o rótulo de botões) e elementos ocultos.
Os testes de navegador conferem que o texto de elemento excluído nunca
chega ao cliente HTTP.

## O que é enviado, para onde e quando

| Quando | Para onde | O quê |
| --- | --- | --- |
| Clique/seleção na página com o painel aberto, Tradutor ou `translate*` | `POST https://traducao2.vlibras.gov.br/translate` | `{"text": "<texto autorizado>"}`. Sem cookies (`credentials: omit`) e sem `Referer` (`no-referrer`). |
| Depois da tradução | `https://dicionario2.vlibras.gov.br/2018.3.1/WEBGL/...` (pelo player) | O player baixa o pacote de cada sinal da glosa, palavra a palavra: **as palavras da glosa chegam a esse servidor**. |
| Abertura do painel | `assetsUrl` (padrão `vlibras.gov.br/app/`) | Página do player, binários Unity, ícones e fontes. |
| Tela Dicionário | `dicionario2.vlibras.gov.br/static/TREES/2018.3.1.json`, `repositorio.vlibras.gov.br/api/tags` e `/tagsigns?tag=` | Nada da página; só a categoria escolhida. |
| Botão "Avaliar" | `POST https://traducao2.vlibras.gov.br/review` | Texto, glosa, nota (`good`/`bad`) e a sugestão digitada. |
| Analytics, **só com opt-in e consentimento** | `POST {host}/i/v0/e/` (PostHog, padrão `us.i.posthog.com`) | Nome do evento, id aleatório por instância (sem perfil), host e origem da página. Nenhum texto da página. |

Antes de `open()` só saem as duas imagens do botão de acesso (de
`assetsUrl`) e, com opt-in, o evento de carregamento do analytics. Nenhum
texto da página sai antes de o painel estar aberto, e nenhum script de
terceiros é carregado.

### Contrato da API de tradução

Conferido manualmente em 15/12/2026 com a frase "Olá, bom dia":

```http
POST https://traducao2.vlibras.gov.br/translate
Content-Type: application/json

{"text":"Olá, bom dia"}
```

```http
HTTP/1.1 200 OK
Content-Type: text/html; charset=utf-8
access-control-allow-origin: <origem da página>

OI BOM DIA
```

A resposta é a glosa em texto puro. O cliente também aceita JSON
`{"traducao": "..."}`, como o original. O preflight `OPTIONS` permite
`Content-Type` e ecoa a origem.

## Persistência (`localStorage`)

Com `VLibrasPersistence.localStorage()` as chaves são as do original (com o
prefixo configurável):

| Chave | Conteúdo |
| --- | --- |
| `@vlibras-widget` | `{"state":{"isOpen":..,"opacity":..},"version":1}`; `isOpen` reabre o painel no próximo carregamento (desligue com `restoreOpenState: false`). |
| `@vlibras/player` | velocidade, legendas e avatar. |
| `@vlibras-theme` | `light` ou `dark` (texto puro). |
| `@vlibras-consent` | resposta ao banner de consentimento do analytics. |
| `@vlibras/dictionary-history` | últimos sinais abertos no Dicionário. |

`VLibrasPersistence.none()` não lê nem grava nada.

## Como funciona

**Original (TypeScript/Preact).** O `vlibras-plugin.js` cria o botão em
shadow DOM e, no primeiro clique, injeta `vlibras-plugin-app.js` como
`<script type=module>`. O app monta `#vlibras-app-root` (shadow DOM com
Tailwind/daisyUI), liga a captura de texto (clique em fase de captura no
`body`), envia o texto ao tradutor e manda a glosa ao player Unity WebGL,
que roda num iframe (`unity/index.html`, `sandbox="allow-scripts
allow-same-origin allow-pointer-lock"`) e conversa por `postMessage`:

- widget → player: `{type: 'unity', object, method, params}`
  (`PlayerManager.playNow`, `setSlider`, `setBaseUrl`, `Change`...);
- player → widget: `{type: 'unity_event', event, data}` com
  `on_load_player`, `on_playing_state_change`, `counter_gloss`,
  `update_progress`, `get_avatar`, `finish_welcome`.

Dentro do iframe, `unity-loader.js` instancia o build Unity 2018.4 a
partir de `playerweb.json`, e uma ponte expõe as funções globais que o
Unity chama (`onLoadPlayer`, `onPlayingStateChange`, `CounterGloss`,
`GetAvatar`, `FinishWelcome`, `SetFullscreen`). O original usa PostHog
(`posthog-js` pelo jsDelivr, amostragem de 7%, só depois do consentimento).

**Port.** Mesma arquitetura, sem framework:

- `package:vlibras/vlibras_core.dart`: núcleo puro (roda na VM): config,
  cliente HTTP sobre um `HttpTransport` trocável, regras de exclusão,
  `beforeTranslate`, estado e controle do player, protocolo, dicionário.
- `package:vlibras/vlibras.dart`: camada de navegador: fachada `VLibras`,
  transporte `fetch`, captura de texto, iframe do player e a interface
  refeita em Dart (shadow DOM, mesmas classes Tailwind; o CSS é gerado do
  `global.css` original por `tool/css/build_css.mjs`).
- `package:vlibras/player_bridge.dart`: ponte em Dart que roda **dentro**
  do iframe (`web/unity/`). É o único lugar com interop JS própria
  (`lib/src/bridge/unity_interop.dart`: `UnityLoader.instantiate`,
  `SystemInfo.hasWebGL`, `SendMessage`, `SetFullscreen`, `Module` e os
  callbacks globais).

### Hospedar os assets

```sh
cd dart/vlibras
dart run tool/build_assets.dart --out build/vlibras \
  [--allowed-origins https://meu.site]
```

Gera `assets/` e `unity/` (binários do Unity do repositório original,
`playerweb.json` com `?v=`, `index.html` e a ponte compilada). Aponte
`assetsUrl` para a pasta publicada. `--allowed-origins` restringe quem pode
comandar o player.

## Diferenças em relação ao original

- **Exclusão de verdade.** No original, `vlibras-ignore` só tira o
  sublinhado do hover: o clique ainda envia o texto, e ancestrais não são
  conferidos. Aqui o elemento e toda a subárvore ficam de fora.
- **Analytics desligado por padrão** e sem script de terceiros (envio
  direto à API de captura do PostHog).
- **Sem `window.vlibras` / `window.plugin`.** A API é a instância Dart.
- **Sem cookies nem `Referer`** nas requisições do widget; a página do
  player usa `referrer` `no-referrer`.
- **`dispose()`** remove tudo; o original não tem desmontagem.
- **Pausa do laço do Unity** com o painel fechado (mensagem
  `vlibras_main_loop`, entendida só pela ponte Dart; com o player oficial
  ela é ignorada).
- **Prazo de carregamento do player**: como no original, sem
  `on_load_player` em 8 s (dobrando até 30 s) o iframe é recarregado; aqui
  cada `update_progress` rearma o prazo, para não recomeçar do zero um
  Unity que ainda está baixando em máquina lenta.
- **Não portados**: guia rápido (tour), arrastar o painel, modo palavra a
  palavra da captura, consulta ao Wiktionary e o filtro de `console` da
  ponte original (os logs do Unity aparecem no console).
- O Dicionário mostra busca, categorias, letras e recentes; o agrupamento
  de conjugações de verbos existe no núcleo (`groupVerbs`) mas não na tela.
- Depois de tocar um sinal estático, o player volta à URL-base anterior
  (com o regionalismo escolhido); o original voltava à URL sem região.

## Desenvolvimento

```sh
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test -p vm
dart test -p chrome
dart test -p chrome -c dart2wasm
node tool/css/build_css.mjs   # requer `pnpm install` na raiz do repositório
```

Os testes nunca chamam o tradutor real: usam um transporte falso e um
player falso (`test/web/fake_player.html`). A prova manual num Chrome real
fica em `tool/browser_proof/`, fora do CI e do pacote publicado. Ela abre
o exemplo, espera o Unity carregar, confere que clicar em conteúdo excluído
não gera requisição, traduz "Olá, bom dia" no serviço real, confere que a
glosa chega ao player, salva uma captura e confere o `dispose`:

```sh
dart compile js -O2 -o example/web/main.dart.js example/web/main.dart
dart run tool/build_assets.dart --out example/web/vlibras
python -m http.server 8765 --bind 127.0.0.1 --directory example/web &
cd tool/browser_proof && dart pub get && dart run bin/proof.dart --out /tmp/vlibras
```

## Licença

Copyright (C) LAViD/UFPB e MGISP (VLibras, obra original).
Port em Dart: obra derivada, distribuída sob a GNU Lesser General Public
License v3.0 ou posterior. Veja [LICENSE](LICENSE) (LGPL-3.0) e
[COPYING](COPYING) (GPL-3.0, incorporada pela LGPL).
