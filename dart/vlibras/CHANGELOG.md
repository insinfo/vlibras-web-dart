# Changelog

## 0.1.0

Primeira versão do port em Dart do VLibras Widget 7.12.3 (cliente web).

- Configuração por objeto (`VLibrasConfig`): URLs dos serviços, avatar,
  posição, persistência, analytics, exclusões e `beforeTranslate`.
- Ciclo de vida completo: `init`, `open`, `close`, `toggle`, `enable`,
  `disable` e `dispose`, que remove do documento todo nó, listener, estilo
  e iframe criados.
- Exclusão de conteúdo: classe `vlibras-ignore` (no elemento e em
  qualquer ancestral), seletores e classes configuráveis, predicado
  `bool Function(Element)` e gancho `beforeTranslate` que altera ou cancela
  o texto. Texto de elemento excluído não é lido nem enviado.
- Analytics (PostHog) desligado por padrão; quando ligado, só envia depois
  do consentimento e sem carregar script de terceiros.
- Persistência configurável: `localStorage` com prefixo próprio, armazenamento
  customizado ou nenhuma; reabertura automática opcional.
- Eventos em `Stream`: aberto, fechado, player carregado, tradução pedida,
  concluída ou bloqueada, e erro.
- Player Unity WebGL no mesmo iframe e protocolo de mensagens do original,
  com ponte própria em Dart (`package:vlibras/player_bridge.dart`).
- Interface refeita em Dart, em shadow DOM, com o CSS (Tailwind v4 +
  daisyUI) e os assets do original: botão de acesso, painel, controles,
  Tradutor, Configurações, Avaliar, Sobre e Dicionário.
- Compila com dart2js e dart2wasm.
