// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Códigos de erro, com as mensagens de `src/core/actions/messages.ts`.
enum VLibrasErrorCode {
  translationError('Não foi possível traduzir o texto.'),
  translationEmptyError('Nenhum dado recebido do servidor.'),
  translationTimeoutError('A tradução demorou muito e foi cancelada.'),
  translationSupersededError(
      'Tradução cancelada por uma solicitação mais recente.'),
  sendReviewError('Não foi possível enviar seu feedback.'),
  sendReviewTimeoutError('O envio do feedback demorou muito e foi cancelado.'),
  signsError('Erro ao buscar os sinais.'),
  signsEmptyError('Nenhum dado recebido do servidor.'),
  signsTimeoutError('A busca dos sinais demorou muito e foi cancelada.'),
  playerLoadError('Não foi possível carregar o player.'),
  playerUnsupported('Seu navegador não suporta WEBGL'),
  hookError('O gancho beforeTranslate lançou uma exceção.'),
  unknownError('Erro desconhecido.');

  final String message;
  const VLibrasErrorCode(this.message);
}
