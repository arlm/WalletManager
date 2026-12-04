# Recuperação, recebimentos por projeto e carteira de viagem

Status: implementações em Android, iOS e web, 2026-12-04.
Correções finais, matriz de aceite e verificações ainda dependentes de observação
manual: [ACCEPTANCE_CLOSURE.md](ACCEPTANCE_CLOSURE.md).
Resultados, adaptações e estado das verificações externas estão documentados em
[PROJECTS_WATCH_VERIFICATION.md](PROJECTS_WATCH_VERIFICATION.md). O contrato
entregue está em [PROJECTS_WATCH_METADATA.md](PROJECTS_WATCH_METADATA.md).

## Base obrigatória de desenvolvimento

Todo o trabalho deste plano deve partir da branch da PR #2:
`codex/bip85-guided-recovery` (https://github.com/arlm/WalletManager/pull/2).
Head remoto verificado em 2026-12-04: `6ea9283bf5bb52222812bdbd650f3c738e61220e`.
Criar as alterações nessa branch ou, quando necessário separar a entrega, em
branches filhas criadas a partir dela, com PRs direcionadas à branch da PR #2.
Antes de cada etapa, conferir a branch e a ancestralidade em relação ao head
atual da PR #2. Não iniciar etapas a partir de `main` ou diretamente da PR #1.

## Base verificada e objetivo

A branch atual `codex/bip85-guided-recovery` já contém contas BIP84,
alocação persistente de endereços, rótulos, exportação de metadados, cartões de
recuperação e criação/recriação BIP85 com comparação de três endereços.
Ver ACCOUNT_WORKFLOWS_PLAN.md, ACCOUNT_METADATA.md, BIP85_GUIDED_PLAN.md e
BIP85_GUIDED_VERIFICATION.md. Preservar esses contratos e suas evidências.
O app hoje não consulta saldo/histórico, assina ou transmite transações.
Descritores de contas, faturas e encerramento com consulta de rede são extensões.

## Decisões propostas

- Distinguir carteira, conta, tipo de endereço e endereço de recebimento.
  Novas contas usam Native SegWit/BIP84. Outros tipos ficam em recuperação avançada;
  mudar o tipo não converte uma conta nem seus endereços existentes.
- Chamar BIP85 de **carteira derivada**: gera outra frase BIP39. A raiz e os
  parâmetros permitem recriá-la; passphrases da raiz e da filha são independentes.
- Projeto organiza recebimentos de uma conta; não cria outra frase. No MVP cada
  projeto vincula uma conta dedicada. Antes de criar outra conta, oferecer reutilizar
  uma existente. Sem histórico consultado, mostrar “atividade desconhecida”, nunca
  declarar uma conta vazia só porque nenhum endereço foi emitido localmente.
- Não empilhar novas contas quando a última não tem uso confirmado: sugerir
  reutilização. Criação avançada exige aviso sobre descoberta e cartão atualizado;
  restauração explícita de conta existente continua disponível.
- Manter geração e recuperação offline. Consultas de rede são opcionais e separadas.
  O MVP não implementa assinatura ou envio; a carteira compatível realiza gastos.

## 1. Cartão de recuperação e ensaio

Fluxo: abrir conta/carteira derivada → cartão → ensaiar → selecionar destino e
versão → encerrar/reabrir sessão de origem → recriar → importar no destino →
comparar referências públicas. Aproveitar o fluxo atual em vez de duplicá-lo.

Cartão legível e JSON versionado: nome, rede, esquema de derivação, caminho da
conta, identificação pública e fingerprint, caminhos/endereços de referência e
maior índice emitido. Para BIP85 incluir aplicação, idioma, quantidade de palavras,
índice, caminho completo e identificações da raiz e filha. Registrar separadamente
se passphrase da raiz e/ou da filha é necessária, sem guardar seu conteúdo.
O fingerprint de quatro bytes é uma referência visual, não identidade única.
Não adicionar descritor ao cartão por padrão: sua exposição é maior.

Avisos: “Não substitui o backup”; “Use a passphrase original, se necessária”;
“Mantenha privado: estes dados podem vincular carteiras”. Nunca incluir palavras,
seed, chave privada ou passphrase em cartão, log, telemetria ou relatório.

Estados: não ensaiado, ensaio iniciado, referências conferidas nesta sessão e
divergência. Histórico exportado serve como registro, não prova atual de recuperação.
Comparar as três referências existentes; distinguir derivação correta de descoberta
de saldo e capacidade de gastar. Destinos só recebem selo de compatibilidade para
combinações de rede, idioma, palavras e passphrase efetivamente ensaiadas.

Aceite: recriação após reinício e importação de metadados; divergências de rede,
passphrase e caminho falham com orientação; nenhum segredo aparece no export;
ensaio independente com fixtures públicas em Android e iOS, com evidência por destino.

## 2. Recebimentos por projeto

Fluxo: Projetos → Freelas → Nova fatura → descrição/valor BTC opcional → reservar
endereço → mostrar QR público e copiar pedido de pagamento → acompanhar/exportar.
Reservar atomicamente antes de exibir; reabrir a mesma fatura reutiliza seu endereço.
Uma nova fatura recebe outro endereço. Cancelamento/expiração nunca libera o índice;
endereços antigos continuam recebendo. Valores usam satoshis inteiros, sem float.

Fatura contém ID estável, projeto/conta/rede, endereço e índice, rótulo, valor opcional,
datas e estado administrativo. Separar estado administrativo (aberta, cancelada,
expirada, arquivada) de pagamento (desconhecido, não observado, parcial, não confirmado,
confirmado, excedente). Sem rede, não atribuir pagamento confirmado. Pagamento tardio
e reorganização da cadeia atualizam o estado sem trocar o endereço.

Exportar rótulos de endereço em JSON Lines BIP329. Manter um JSON próprio versionado
para faturas, relações, cursores e estados: BIP329 não substitui esse backup.
Importar com limites, validação, prévia e tratamento explícito de conflitos.

Gap limit: mostrar emitidos, maior índice emitido e atividade conhecida, com altura
e horário da última consulta. Alertar conforme o perfil do destino; 20 não é um
limite universal. Offline, tratar sequências sem uso como desconhecidas e usar
emissão acumulada como aviso conservador. Exportar faixa de descoberta e orientar
rescan até o maior índice emitido, inclusive se houver lacunas anteriores.

Aceite: duas faturas distintas geram endereços distintos; reinício, falha de escrita,
importação e concorrência não reutilizam índices; exportação BIP329 abre em destino
qualificado; testar lacuna longa e pagamento tardio em fixture de cadeia controlada.

## 3. Conta só para acompanhar e histórico

Entregar primeiro exportação/importação pública offline; depois consulta de cadeia.
Usar descritores BIP380 com expressão `wpkh` conforme BIP382: origem da chave,
xpub de conta, ramo externo `/0/*`, interno `/1/*` e checksum. Exportar os dois
descritores separadamente para compatibilidade inicial. Declarar rede e faixa de
descoberta no envelope, pois o descritor sozinho não carrega todo o contexto.
Validar checksum, rede, origem e subconjunto suportado; rejeitar chaves privadas e
scripts não suportados. Não prometer suporte universal a xpub/zpub ou destinos.

Fluxo: Conectar só para acompanhar → importar → revisar conta/rede/faixa → aviso
“Compartilhar o descritor expõe endereços e histórico desta conta” → confirmar.
Derivar endereços públicos sem abrir a raiz. Conta pública não oferece revelação
de palavras, BIP85 ou gasto. Evitar dois emissores de faturas na mesma conta:
definir um emissor autorizado; backup local não resolve coordenação entre aparelhos.

Criar interface ChainReader comum conceitualmente às três plataformas, com servidor
configurável (proposta: API compatível com Esplora), timeouts, paginação, validação
de respostas e testes determinísticos. Selecionar endpoint é configuração explícita;
explicar quais endereços ele recebe. Não transmitir raiz ou descritores completos.
Exibir saldo confirmado, não confirmado, sincronização incompleta e última altura.
Consultar recebimento e troco, alcançando a faixa emitida registrada e lookahead
configurável; nunca concluir saldo zero de uma busca incompleta ou falha de rede.

Aceite: conta pública deriva os mesmos endereços da conta privada nas três plataformas;
funciona sem raiz; erro, rescan, lacunas, reorg e indisponibilidade não viram saldo zero.
Qualificar interoperabilidade por aplicativo e versão, com fixtures públicas.

## 4. Carteira de viagem e encerramento guiado

Fluxo: Nova carteira derivada → finalidade Viagem → parâmetros/backup → ensaio →
importar somente a filha no celular de destino → remover sessão da raiz da origem.
A raiz deve permanecer no ambiente de origem/offline; nunca transferi-la ao celular
de viagem. Limpar a sessão não prova ausência de cópias anteriores: explicar essa
limitação. Configuração inicial no próprio celular com raiz já importada não pode
receber selo de “raiz mantida fora deste aparelho”.

O orçamento é uma anotação do valor destinado à viagem, não restrição criptográfica.
Registrar financiamento planejado e observado separadamente. Gastos/transferência
de retorno acontecem na carteira externa; WalletManager só acompanha.

Encerrar: sincronizar recebimento/troco → revisar saldo, transações não confirmadas
e faturas abertas → orientar transferência externa do restante → conferir novamente
→ exportar metadados/cartão → arquivar. Saldo positivo, recebimento pendente ou
consulta incompleta impedem o estado “encerramento conferido”; oferecer “arquivar
sem conferência” com motivo explícito. Arquivar é reversível, preserva índices,
não revoga chaves e não impede depósitos futuros. Reabrir e destacar atividade
tardia na próxima sincronização; não prometer alertas de fundo no MVP.

Aceite: saldo positivo, mempool, falta de rede e descoberta incompleta não produzem
confirmação de encerramento; arquivar/desarquivar preserva todos os registros;
depósito tardio permanece detectável. Não é possível garantir ausência de depósitos futuros.

## Contrato de dados e migração

Adicionar modelos Project, Invoice, WatchOnlyAccount, ChainSnapshot e TravelLifecycle;
ligar aos IDs atuais de conta/carteira, nunca somente ao fingerprint. Manter segredos
fora da persistência atual. Snapshots são cache com fonte, rede, altura e data, não
autoridade permanente. Não exportar cache como confirmação de saldo atual.

Definir schema v2 em docs antes da UI, com fixtures compartilhadas, migração v1→v2
transacional/idempotente, reserva monotônica, controle de revisão e recuperação de
escrita interrompida. Exportação nunca reduz cursores nem desfaz reservas BIP85.
Versões antigas devem rejeitar v2 com mensagem clara. Não alterar silenciosamente
as identidades, a derivação legacy ou os registros existentes.

## Ordem de entrega

| Etapa | Entrega nas três plataformas | Dependência / saída |
|---|---|---|
| 1 | Schema v2, terminologia e migração | fixtures e contrato revisáveis |
| 2 | Cartão e ensaio consolidados | etapa 1; reaproveitar BIP85 existente |
| 3 | Projetos, faturas offline e BIP329 | etapa 1; emissão durável |
| 4 | Descritores e conta pública offline | etapa 1; interoperabilidade qualificada |
| 5 | ChainReader, descoberta e pagamentos | etapas 3–4; endpoint configurável |
| 6 | Viagem e encerramento guiado | etapas 2 e 5; estados seguros |

Cada etapa entrega Android Compose/Material 3 Expressive, iOS SwiftUI/Liquid Glass
com fallback e web Material 3. Não liberar uma etapa como completa enquanto houver
lacunas de paridade não documentadas. Não atualizar toolchains sem necessidade;
se necessário, verificar a matriz Kotlin/Compose/AGP/Gradle/JDK antes.
Commits Conventional Commits por propósito: contrato, núcleo/migração, interfaces
por plataforma e evidências. Este planejamento não autoriza merge ou release.

## Verificação para cada etapa

- Vetores públicos comuns: BIP84/BIP85, passphrases independentes, conta/rede errada,
  checksums, BIP329, descritores externos/internos e índices de fronteira.
- Regressão: metadados v1, legacy explícito, importação conflitante, concorrência,
  armazenamento corrompido, interrupção entre reserva e QR, dados sem segredos.
- Android: testes unitários, build, lint e Compose UI; iOS: WalletCore, build e UI tests.
  Web: unitários, build e Playwright mobile/desktop, temas claro/escuro, teclado e foco.
- Acessibilidade: leitores de tela, texto ampliado, contraste e navegação nativa;
  QR real em aparelhos quando validar importação óptica. Registrar aparelhos físicos
  separadamente de simuladores/emuladores e testes de imagem.
- Cadeia: regtest/fixtures controladas para pagamentos parciais, excedentes, reorg,
  troco, lacunas e depósitos após arquivar. Nenhum teste exige fundos ou segredos reais.
- Atualizar evidências e capturas por etapa. Não reclassificar antigos ensaios de
  endereços como prova de gasto, saldo recuperado ou novos fluxos completos.

## Referências

- Contas e tipos: https://trezor.io/guides/trezor-suite/manage-accounts-in-trezor-suite
- Descoberta: https://docs.btcpayserver.org/FAQ/Wallet/#the-gap-limit-problem
- Exportação filha: https://coldcard.com/docs/bip85/
- BIP84: https://github.com/bitcoin/bips/blob/master/bip-0084.mediawiki
- BIP85: https://github.com/bitcoin/bips/blob/master/bip-0085.mediawiki
- Descritores: https://github.com/bitcoin/bips/blob/master/bip-0380.mediawiki
- Expressão wpkh: https://github.com/bitcoin/bips/blob/master/bip-0382.mediawiki
- Rótulos: https://github.com/bitcoin/bips/blob/master/bip-0329.mediawiki
