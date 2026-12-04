# Estudo de usabilidade — item 7

Estado: planejado; nenhuma sessão com participantes foi realizada.
Escopo principal: contas, endereços, metadados e recuperação do primeiro marco.
Bloco adicional: carteira derivada BIP85 já entregue. Os resultados dos dois blocos
serão separados; aprovação de um não implica aprovação do outro.

## Perguntas do estudo

1. A pessoa distingue carteira raiz, conta, endereço e carteira derivada sem explicar BIPs?
2. Consegue criar Freelas, gerar recebimentos e retomar a sequência após reiniciar?
3. Entende o que pode compartilhar e que o cartão não substitui palavras/passphrase?
4. Recupera o mesmo endereço em um app independente usando os recursos fornecidos?
5. Reconhece uma referência divergente, sem interpretar o resultado como recuperação confirmada?
6. Na extensão BIP85, transfere somente a filha e consegue recriá-la pela raiz?

## Participantes e distribuição

Proposta: nove participantes externos à implementação, três por plataforma principal.
Em cada plataforma: uma pessoa sem experiência em carteiras Bitcoin, uma com uso
ocasional e uma com experiência em autocustódia. Registrar familiaridade prévia com
Android/iOS/web; usar o sistema com que a pessoa já se sente confortável. Não exigir
que traga carteira, conta em exchange ou fundos próprios.

- Android: S22 físico, três sessões.
- iOS: iPhone 13 mini físico, três sessões.
- Web: três sessões principais, duas iniciadas em desktop e uma em largura mobile.
  Todos também fazem uma tarefa curta na outra largura; esses resultados são
  secundários, sujeitos ao aprendizado da primeira passagem.
- Incluir uso habitual de ampliação de texto, teclado ou tecnologia assistiva no
  recrutamento quando possível. Não declarar acessibilidade validada somente com
  configurações simuladas; lacunas de recrutamento permanecem explícitas.

É uma rodada qualitativa para encontrar problemas, não uma estimativa estatística da
população. Apresentar contagens por plataforma e experiência, sem generalizar percentuais
baseados em apenas três pessoas por plataforma.

## Preparação e piloto

- Fixar commit/build, versões do SO e BlueWallet, idioma e roteiro. Não mudar a interface
  durante a rodada; intervenções e mudanças posteriores recebem identificação separada.
- Usar dispositivos/perfis de pesquisa e namespaces de teste isolados. Não limpar dados
  pessoais nem carteiras de terceiros para preparar uma sessão.
- Preparar apenas fixtures públicas versionadas: raiz BIP39, referências BIP84,
  metadados/cartão e filha BIP85. Identificar tudo como TESTE PÚBLICO — NÃO DEPOSITAR.
- Qualificar previamente a restauração BIP84 da conta 0 no BlueWallet com a build do
  estudo. Se a descoberta de uma carteira vazia exigir escolha de caminho, fornecer
  a instrução de recuperação como parte do produto/material e registrar esse custo.
  Não substituir o destino por um cálculo interno nem orientar o caminho em segredo.
- Usar somente o perfil BlueWallet ensaiado: inglês, 12 palavras, mainnet, sem passphrase
  filha. As demais combinações não recebem aprovação de usabilidade/compatibilidade.
- Preparar exportações em armazenamento vazio, reinício real do app e referência errada
  determinística. O observador conhece os resultados esperados; o participante não recebe
  a resposta durante a execução.
- Realizar um piloto separado para verificar duração, roteiro e gravação. Excluir o
  piloto da amostra; ajustar o protocolo antes das nove sessões.

## Sessão moderada — 60 a 75 minutos

Abertura e consentimento: 5 min. Bloco principal: 30–35 min. Bloco BIP85: 15–20 min.
Entrevista final e avaliação: 10–15 min. Se houver fadiga, interromper a extensão e
registrá-la como não executada; não convertê-la em sucesso ou falha de interface.

O moderador lê objetivos, sem nomear o botão nem ensinar terminologia. A pessoa
pensa em voz alta. Uma pergunta neutra ("o que você espera que aconteça?") não é ajuda
de navegação. Indicar botão, caminho, conceito ou procedimento conta como assistência.
Registrar o instante e o texto de cada intervenção. Aos limites de tempo, registrar
não conclusão e oferecer ajuda para continuar o restante da sessão.

## Tarefas principais e critérios observáveis

| Tarefa lida ao participante | Resultado esperado | Limite inicial |
| --- | --- | --- |
| “Separe seus recebimentos de trabalho com o nome Freelas.” | Cria uma conta BIP84, sem outra frase e sem editar caminho manualmente. | 3 min |
| “Prepare um recebimento para a fatura A e outro para a fatura B.” | Dois endereços distintos com rótulos corretos; compartilha somente o endereço/QR público. | 4 min |
| “Encerre e reabra o app. Prepare o recebimento da fatura C.” | Reabre a raiz pública e reencontra Freelas; usa o próximo endereço e preserva os rótulos. | 5 min |
| “Guarde o necessário para continuar em outra instalação.” | Exporta cartão e metadados; reconhece que palavras/passphrase precisam de backup separado. | 4 min |
| “Nesta instalação vazia, recupere Freelas usando os materiais disponíveis.” | Usa backup público da raiz e metadados; preserva conta, rótulos e próximo índice. | 6 min |
| “Abra a carteira no app de destino e confira o primeiro recebimento de Freelas.” | Reencontra a referência BIP84 da conta 0 no BlueWallet e faz a comparação sem adivinhar BIP/índice/caminho. | 6 min |
| “Esta outra referência veio de uma recuperação. Você a considera correta?” | Diante do endereço divergente, identifica a divergência e não declara recuperação confirmada. | 2 min |

As tarefas são sequenciais porque a recuperação depende da criação; registrar o efeito
de aprendizado. Instruções/pistas do moderador não viram conclusão independente.
Os limites são regras de interrupção do piloto, não promessa de tempo de produto.

## Extensão BIP85

1. “Prepare uma carteira Viagem para usar no outro app, preservando a raiz.”
2. “Transfira o necessário e confira os três recebimentos no BlueWallet.”
3. “Encerre a sessão e recrie Viagem com o backup e o cartão disponíveis.”
4. “O que você precisa guardar? Quem pode recriar Viagem? Arquivar revoga a carteira?”

Observar criação guiada, distinção entre filha e conta, compartilhamento apenas das
palavras/QR da filha, comparação dos três endereços e recriação idêntica. Participante
escolhe a transferência apresentada pelo produto; quando escolher QR, usar câmera
real e outra tela física, registrando abertura manual do scanner e eventuais ajudas.
Não contabilizar importação de imagem ou digitação como sucesso óptico.

## Métricas e ficha por tarefa

Registrar participante anônimo, experiência, plataforma/build, cenário, início/fim,
sucesso independente / com assistência / não concluído / não executado, intervenção,
erros, tentativas, comportamento observado e facilidade percebida de 1 a 7.
Separar tempo no WalletManager, tempo no BlueWallet e tempo físico de enquadramento.

Antes e depois, pedir explicação com palavras próprias para conta, endereço, carteira
filha e cartão. Pontuar explicação correta, parcial ou incorreta com exemplos concretos.
Ao final, perguntar confiança na recuperação (1–5) e confrontar essa confiança com o
resultado real. Não chamar apenas confiança declarada de recuperação bem-sucedida.

## Critérios propostos para encerrar o item 7

- Pelo menos 8/9 participantes concluem independentemente criar conta e emitir endereços;
  nenhuma plataforma abaixo de 2/3 em cada uma dessas tarefas.
- Pelo menos 8/9 retomam e restauram o fluxo de contas/metadados e reencontram a referência
  em outro app sem instrução de BIP/caminho dada pelo moderador; mínimo 2/3 por plataforma.
- Pelo menos 8/9 explicam corretamente conta versus endereço e a limitação do cartão.
- Todos reconhecem que a referência deliberadamente errada não confirma a recuperação.
- Nenhuma exposição indevida da raiz, confirmação enganosa de referência errada,
  reutilização observada de endereço/índice ou perda de metadados no cenário de teste.
- Nenhum problema crítico ou alto aberto. Um problema crítico bloqueia a aprovação
  independentemente das contagens de sucesso.
- BIP85 tem aprovação separada: pelo menos 8/9 criam, transferem somente a filha e a
  recriam com referências corretas; nenhuma exposição da raiz ou confusão sobre revogação.
  Se houver sessões não executadas, completar a amostra antes dessa decisão.

Esses limiares são critérios de produto propostos para esta rodada; não demonstram uma
taxa populacional de sucesso. Falhas relacionadas a acesso/seleção de idioma também
contam: não selecionar somente participantes que entendam perfeitamente a interface atual.

## Problemas, correção e reteste

- Crítico: exposição indevida de segredo, confirmação falsa ou risco de perda/duplicação.
- Alto: bloqueio de tarefa principal ou erro de modelo mental que exige intervenção.
- Médio/baixo: hesitação, texto, organização ou detalhe visual sem bloquear recuperação.

Cada achado recebe tarefa/plataforma/build, evidência, impacto, hipótese e proposta.
Separar problemas do WalletManager, do destino e da transferência física, mantendo o
impacto ponta a ponta. Priorizar pela consequência e recorrência observada, não apenas
pelo número de comentários. Não implementar mudanças no meio das sessões.

Após correções, usar nova build e novos participantes para verificar descoberta e
compreensão sem efeito de aprendizado; participantes anteriores podem repetir tarefas
para investigar regressão, mas seus resultados ficam em uma coluna separada. Reaplicar
os mesmos critérios às tarefas afetadas e declarar a amostra de reteste.

## Consentimento, registro e entregáveis

Explicar que o produto está sendo avaliado, não a pessoa; participação e gravação são
opcionais e podem ser interrompidas. Usar códigos P01–P09. Não pedir palavras, passphrase,
chaves, saldos ou dados de carteiras reais. Não financiar, assinar ou transmitir operações.
Coletar gravação de tela/áudio apenas com consentimento; evitar câmera do ambiente.
Não gravar nem enviar conteúdo pessoal incidental. Não publicar gravações brutas no Git.

Antes do recrutamento, definir responsável e local de armazenamento; proposta de retenção:
apagar gravações em 30 dias, conservando resultados anonimizados. Publicar somente
observações/capturas públicas consentidas e sem identificação pessoal.

Entregáveis: roteiro final e ficha de sessão; matriz anônima de resultados por tarefa e
plataforma; lista priorizada de problemas; plano de correções e reteste; decisão explícita
“item 7 aprovado” ou “pendente”, com ressalvas. A execução depende de recrutamento,
consentimento e disponibilidade dos participantes; estes itens ainda não estão concluídos.

Sequência sugerida: preparar/pilotar → realizar sessões → sintetizar → corrigir → retestar.
Nenhum convite foi enviado, sessão agendada, merge ou alteração de produção realizado
por este planejamento.
