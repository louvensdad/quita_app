# Decisões do app nativo

Registro pedido pelo `PROMPT-MESTRE.md` do design kit (seção 1). Data: 27/11/2026.

## Base

- **Flutter 3.50 stable**, já instalado em `~/development/flutter`. Nesta versão o Material saiu do SDK para o pacote `material_ui`; todo o app importa `package:material_ui/material_ui.dart`.
- **Projeto novo** em `quita_mobile/`, ao lado de `quita_app/` (web e backend Java). O protótipo de `05-projeto-anterior` foi auditado e não reaproveitado: era um arquivo único, usava `double` para dinheiro, tinha cores fora do kit e um motor simplificado.
- **Motor financeiro portado** de `quita_app/public/js/engine.js` (versão 3.0.0), em centavos inteiros, com os mesmos 22 cenários de teste. Domínio em Dart puro (`lib/domain/`), sem Flutter nem rede.
- **Mês 1 do plano é o mês atual**, como na versão web corrigida em 19/11/2026.

## Diferenças em relação à arquitetura sugerida pelo kit (seção 4)

| Sugestão do kit | Fase 1 | Motivo e plano |
| --- | --- | --- |
| Riverpod | `ChangeNotifier` + `InheritedNotifier` (`AppScope`) | Um estado só, sem dependência extra nesta fase. Troca simples se o estado crescer. |
| go_router | `Navigator` por aba dentro de `IndexedStack` | Atende a regra do kit: subpáginas mantêm a aba ativa e a barra visível. Deep links entram com go_router na fase de notificações. |
| Drift/SQLite | `shared_preferences` com JSON versionado, atrás da interface `StateStore` | Modo convidado sem segredos. A troca por Drift fica isolada em `data/`. |
| fl_chart | Gráfico próprio (`shared/chart.dart`) | Eixos, legenda, valor por toque e tabela equivalente, sem dependência. |
| flutter_secure_storage | não usado | Ainda não há credenciais. Entra com o login. |

## Regras de produto aplicadas

- Dinheiro sempre em centavos (`int`). Datas civis locais; vencimento 29 a 31 vira o último dia em meses menores.
- Registro de pagamento não é transferência. Correção de saldo não é pagamento. Desfazer cria evento de reversão; nada é apagado do histórico.
- Dívida atrasada: o vencimento deste mês passou e os pagamentos registrados no mês não cobrem a parcela.
- Progresso sem pagamentos registrados aparece como "—", nunca 0% inventado.
- Dados de exemplo: os da versão web original, sempre identificados como exemplo. Dados próprios começam sem dívidas e sem nome inventado.
- Modo discreto mascara valores nas telas, no gráfico e na tabela do gráfico.
- Dica do orçamento é local e baseada em regras, e diz isso.

## Login

Authorization Code com PKCE no navegador do sistema (**flutter_appauth**). A senha nunca é digitada no app. Sem provedor configurado no build, o botão fica desativado e a tela explica. Login com Google e Apple só quando configurado no provedor e aprovado pelas lojas. Detalhes na fase 4.

## Fonte e ícones

- Plus Jakarta Sans 400 a 800 (licença SIL OFL, `assets/fonts/OFL.txt`), baixada do pacote fontsource.
- Os 34 ícones SVG do kit, tingidos por `ColorFilter`. Marca: `quita-app-icon.svg` do kit; `quita-mark.svg` é a mesma arte sem o quadrado de fundo.
- Ícones do app (Android e iOS) gerados de `quita-icon-1024.png` do kit.

## Ilustrações

As artes 3D das imagens (montanha, moedas, baú, alvo) não vieram como arquivos separados. A apresentação usa uma ilustração original desenhada em código (sol, cidade, caminho). As telas usam ícones grandes com brilho contido no lugar das artes.

## Fase 2 (27/11/2026): Guardar, Calendário, Simular, Negociar, Conexões

- **Guardar** usa "Registrar valor guardado", não "Depositar agora": o app não move dinheiro. Retirada acima do registrado é recusada. Desfazer cria reversão; desfazer um depósito que já foi retirado é recusado para a caixinha não ficar negativa.
- A **projeção até a meta** conta só os aportes, sem rendimento, para não prometer ganho. O simulador de rendimento é separado e diz que é estimativa antes de impostos e taxas. Se a dívida mais cara cobra mais do que a taxa simulada rende, a tela avisa.
- **Calendário**: a legenda do kit (receita, despesa, pagamento) virou recebimento, vencimento e pago, porque o app não registra despesas por dia. O recebimento é referência, não saldo de conta. Dívidas atrasadas aparecem primeiro nos próximos vencimentos.
- **Simular**: os atalhos começam com os valores da versão web (bico de R$ 200 por 3 meses, extra de R$ 500, imprevisto de R$ 400, queda de R$ 500 por 2 meses a partir do mês 2). Aplicar muda só o valor mensal e a estratégia, depois de confirmação.
- **Negociar**: o kit mostra opções com botão de escolha; aqui não há "escolher" porque o app não aceita acordo. Há comparação, registro no histórico e mensagem para copiar. A troca de mensagens é só pelo canal oficial do credor.
- **Conexões**: o kit mostra bancos com "Conectar". Sem fornecedor de Open Finance autorizado, a tela não lista bancos e explica por quê.
- **Cópia dos dados** pela área de transferência, sem dependência nova de arquivos ou compartilhamento. Restaurar substitui tudo, depois de mostrar o que a cópia traz e quais dívidas têm o mesmo nome.
- **Lembretes e .ics** ficam para a fase de notificações, que vai trazer os plugins de notificação local e de compartilhamento.
- Correções que valem para todo o app: a barra de progresso não pintava o preenchimento (o componente encolhia para a fração); a folha de confirmação estourava com texto longo; listas dentro de cartões não mostravam o efeito de toque.

## Fase 3 (27/11/2026): lembretes, .ics e abertura

- **flutter_local_notifications** com fuso do aparelho (**flutter_timezone** + **timezone**) e **share_plus** para o .ics. Ficam atrás da interface `DeviceServices`; os testes usam `MemoryDeviceServices`.
- **Agendamento inexato** (`inexactAllowWhileIdle`): dispensa a permissão de alarme exato, que o Android restringe. O aviso pode chegar com até uma hora de atraso, o que é aceitável para vencimento.
- **Janela de 3 meses** por dívida, até 60 avisos (o iOS limita a 64). O app reagenda tudo a cada mudança e ao abrir; o receptor de reinício do Android reagenda depois de ligar o aparelho.
- **Valores ocultos por padrão**: a notificação aparece na tela bloqueada. A pessoa pode ligar valores. O nome da dívida aparece, para o aviso servir para alguma coisa.
- **Mês já pago não avisa**: se os pagamentos registrados no mês cobrem a parcela, o aviso do mês sai.
- **compileSdk 37**, exigido pelo plugin. O `targetSdk` continua o padrão do Flutter, então o comportamento do app no Android não muda.
- **Abertura**: fundo `#03110D` do kit no Android 12+ (`values-v31`), nos Androids antigos (`launch_background`) e no iOS (`LaunchScreen.storyboard`). Ícone monocromático próprio para a barra de status (`ic_stat_quita`).
- Importar uma cópia dos dados não traz a configuração de lembretes: ela depende da permissão deste aparelho.

## Fase 4 (27/11/2026): conta e sincronização manual

- **Provedor no build**, por `--dart-define` (`QUITA_OIDC_ISSUER`, `QUITA_OIDC_CLIENT_ID`, `QUITA_API_URL`). Só https é aceito, exceto endereços locais (127.0.0.1, localhost, 10.0.2.2). O HTTP local só é liberado no manifesto de depuração do Android.
- **Sessão no armazenamento seguro** (**flutter_secure_storage**: Keystore no Android, Keychain no iOS). O escopo `offline_access` mantém a pessoa conectada no celular, e o token é renovado antes de cada chamada que estiver perto de expirar. Se a renovação falhar ou a API responder 401, a sessão local é encerrada sem abrir o navegador.
- **Sair revoga o token de renovação** (RFC 7009, endpoint achado na descoberta do OIDC) e depois encerra a sessão no provedor. O logout do OIDC sozinho não derruba a sessão offline: no teste, ela continuava ativa no Keycloak. As duas etapas são de melhor esforço: a sessão local é apagada de qualquer forma.
- **Sincronização manual, com prévia**. Enviar usa `POST /api/v1/data/import`, que é idempotente por `importKey`. Cada item leva uma chave estável: a da conta, se veio de lá, ou uma da instalação. Pagamentos desfeitos e datas futuras não vão. Trazer usa `GET /api/v1/data/export` e passa pela mesma revisão da restauração de cópia antes de substituir. Enviar não atualiza o saldo de uma dívida que já existe na conta, e a tela diz isso.
- **Autorização de envio**: antes do primeiro envio, o app pede o consentimento `DATA_SYNC` (termos de 2026-11-25), que pode ser revogado em Conexões.
- **Primeiro acesso com conta**: se a conta já tem dados, eles viram os dados do aparelho e o app abre nas abas. Se estiver vazia, o app segue para a escolha de como começar.
- **Android: sem `taskAffinity=""`** na atividade principal. O modelo do Flutter traz esse atributo, e com ele o retorno do navegador abre em outra tarefa e o AppAuth descarta a resposta ("No stored state").
- **Realm de teste**: as pessoas importadas pelo arquivo não recebem o papel padrão do realm, e sem ele o Keycloak recusa o `offline_access`. O arquivo agora dá `default-roles-quita` a `ana` e `bruno`. Num provedor real, quem se cadastra recebe esse papel.

## Evolução, fase B (27/11/2026): orçamento com lançamentos

- **Lançamentos num objeto próprio** (`ledger` no arquivo, versão 3), com sequência de ids separada. A renumeração feita ao trazer dados da conta não os afeta. Arquivos da versão 2 abrem com lançamentos vazios. Uma cópia sem `ledger` (versão antiga) não apaga os lançamentos do aparelho.
- **Sem banco SQLite por enquanto.** Com 6.000 lançamentos (cerca de 16 anos de uso intenso), o arquivo tem 1,3 MB, salva em cerca de 25 ms e carrega em cerca de 30 ms. A troca só vale quando uma medição mostrar necessidade.
- **Nada conta duas vezes.** Transferência entre contas próprias e pagamento de fatura ficam fora do total. Compra no crédito conta na data da compra, e parcelada conta a parcela de cada mês, com o resto da divisão na primeira. Pagamento de dívida continua registrado em Dívidas e aparece na categoria "Dívidas", lido de lá. O formulário avisa para não lançar de novo.
- **Real e projetado separados.** Recorrente nunca vira lançamento sozinho: até a pessoa confirmar, é "previsto" e fica fora do gasto registrado. Data futura não é aceita num lançamento. O que já existia no orçamento virou "Planejado para o mês".
- **Sugestão, não reclassificação.** A categoria escolhida ensina a sugestão para a mesma descrição (ou a mesma primeira palavra). Corrigir um lançamento não muda os outros. Receita nunca é sugerida para gasto.
- **Limite com ajuda.** Atenção a partir de 80% do limite, ou quando o ritmo do mês leva a passar dele (só depois do 5º dia, para uma compra grande no começo não alarmar). As mensagens dizem quanto resta e quantos dias faltam, sem bronca.
- **Comparação justa.** A média usa só os até 3 meses anteriores com algum registro (mês vazio não é "gasto zero"). No mês corrente só aparecem as categorias acima da média, porque gastar menos antes de as contas chegarem é o esperado.
- **Remover guarda o registro** (`voidedAt`) para poder desfazer.
- **Categorias padrão não saem.** As criadas pela pessoa só saem quando nenhum lançamento ou recorrente as usa.

## Evolução, fase C (27/11/2026): quanto posso gastar

- **Três tipos de dinheiro.** Real é o saldo informado. Estimado é o saldo informado ajustado pelos lançamentos registrados depois dele. Projetado são as contas, parcelas, reserva e gastos do dia a dia previstos. A tela sempre diz qual é qual.
- **Saldo informado, não lido do banco.** Sem Open Finance contratado, a pessoa informa o saldo de cada conta. A conta da reserva pode ficar fora do disponível.
- **Ajuste sem contar duas vezes.** Depois do saldo informado, débito, Pix, dinheiro, boleto, fatura e pagamentos de dívida diminuem a estimativa, e receitas aumentam. Compra no crédito só pesa quando a fatura é paga. Transferência entre contas próprias não muda o total. Só ajusta o que aconteceu (pela data) a partir do dia do saldo e foi registrado depois dele: uma conta paga dias antes e confirmada agora já está no saldo. Isso foi achado no emulador, ao confirmar o aluguel de 10/11.
- **Janela até o próximo recebimento.** Ela vai de hoje até a primeira receita prevista e não confirmada (recorrente, ou o dia de recebimento do orçamento). Renda prevista nunca entra como dinheiro. Sem previsão (renda variável), a janela vai até o fim do mês.
- **Comprometido na janela:**
  - recorrentes e contas a pagar não confirmados, inclusive os vencidos, marcados como "venceu sem confirmação";
  - parcelas de dívida que faltam no mês e as do mês seguinte que caem antes do recebimento;
  - a reserva planejada menos o que já foi registrado em Guardar no mês;
  - os gastos do dia a dia, estimados pelo que resta dos limites (proporcional à janela) ou, sem limites, pela média diária dos até 3 meses anteriores (sem recorrentes e sem dívidas). Sem nenhum dos dois, a tela avisa que eles não entram.
- **"E se eu gastar?"** Quando não cabe, mostra de onde sairia o que falta: primeiro o dia a dia, depois a reserva, depois as contas e as parcelas.
- **Recorrentes com frequência:** mensal, quinzenal (dois dias do mês), semanal (dia da semana) e uma vez (conta a pagar com data). As confirmações cobrem as datas do mês em ordem.
- **Hoje:** o cartão "Disponível no orçamento" (planejado, mensal) continua. O cartão "Meu dinheiro hoje" (estimado, até o recebimento) entra logo abaixo, com nome e explicação próprios.

## Evolução, fase D (27/11/2026): avisos e prevenção

- **Níveis do documento:** importante (pode faltar dinheiro para algo essencial: falta de dinheiro antes do recebimento, parcelas que não cabem, atrasos), atenção (risco de passar do orçamento: limite, plano acima do disponível, parcelas acima de 20% da renda) e informativo (acompanhamento).
- **Assuntos escolhidos pela pessoa:** vencimentos e dívidas, orçamento do mês, risco de faltar dinheiro, limites, gastos acima do normal, cobranças que se repetem, compras parceladas e oportunidades de economizar. Também dá para escolher o nível mínimo.
- **Sem repetição sem informação nova.** Cada aviso tem uma assinatura com os números que importam, em faixas (por exemplo, a falta de dinheiro em degraus de R$ 50). "Entendi" esconde o aviso até a assinatura mudar. A notificação no celular sai uma vez por situação (id e assinatura) e o registro expira em 60 dias.
- **Regras conservadoras, para não alarmar à toa:**
  - "Acima do normal" pede pelo menos 2 meses anteriores com registro, média de R$ 50 ou mais, 25% e R$ 50 acima da média. Não repete o que o limite já avisou e ignora parcelas de compras antigas.
  - "Cobrança que se repete" pede a mesma descrição uma vez por mês em 3 dos últimos 4 meses, com valor a até 5% da mediana. Assinatura tem preço fixo; mercado e cinema variam.
- **Economia realista:** só sugere voltar à própria média nas categorias flexíveis (lazer, compras, assinaturas, alimentação), até R$ 300. Não aparece quando já falta dinheiro.
- **Notificação só do que é importante e urgente** (falta de dinheiro), sem valores na tela bloqueada. Usa a permissão dos lembretes: com os lembretes desligados, não notifica. Sai no horário dos lembretes, ou em 30 minutos se esse horário já passou (à noite, no dia seguinte).
- **Defeito corrigido no agendador:** os minutos eram descartados, e um aviso das 17h38 virava 17h00, já no passado. Ele foi achado no emulador. Lembretes de vencimento sempre caem em hora cheia, por isso não tinha aparecido. Agora horários passados são pulados, e um agendamento recusado não impede os outros.


## Evolução, fase E (27/11/2026): reserva e sonhos

- **Guardado é só o registrado.** A contribuição planejada fica num campo à parte, com o rótulo "ainda não é guardado". A barra de progresso, o "faltam" e a projeção usam apenas os valores registrados.
- **Reserva sem valor único.** O valor sugerido parte das despesas essenciais do orçamento. Sem elas, usa a média gasta nos últimos 3 meses. O tamanho segue a renda:
  - 3 meses quando as receitas dos últimos meses fechados variam até 20%;
  - 6 meses quando variam mais, ou quando há recebimento semanal ou quinzenal;
  - 4 meses sem dados.
  A pessoa escolhe entre 3, 4, 6 e 9 meses ou digita outro valor.
- **Valor por mês pelo prazo:** o que falta dividido pelos meses até o mês do prazo (no mínimo 1), arredondado para cima em reais. A projeção conta só as contribuições, sem rendimento, para não prometer ganho.
- **Guardar ou quitar (6.3):**
  - O mesmo valor mensal é dividido de quatro formas: tudo na meta, um quarto, metade ou nada na meta. O resto entra no plano de dívidas e é simulado pelo motor de sempre.
  - Depois da quitação, a conta passa o valor todo para a meta. Assim "acelerar" mostra quando a meta chega mesmo começando depois.
  - A sugestão segue esta ordem: plano que não cobre as parcelas mínimas → acelerar; reserva menor que um mês de essenciais → pequena quantia; dívida a 3% ao mês ou mais → acelerar; de 1% a 3% → dividir; juros baixos → manter. Sem taxa informada, a tela diz isso.
  - Nada muda sem a pessoa aplicar. Aplicar muda a contribuição da meta e soma a parte das dívidas ao valor mensal do plano, com confirmação. Pagamentos registrados não mudam.
- **Cabe no mês?** A sobra é renda menos essenciais menos plano de dívidas menos as outras metas. Quando a contribuição passa disso, a tela avisa que tiraria dinheiro de uma obrigação.
- **Metas e "Quanto posso gastar":** a reserva do orçamento continua sendo o valor que o cálculo da fase C separa. O cartão "Plano do mês para as metas" mostra quando ela difere da soma das contribuições e oferece usar a soma, só se a pessoa tocar.
- **Banco:** texto livre informado pela pessoa. A atualização automática pelo banco depende do Open Finance (fase H) e aparece como indisponível.
- **Prioridade** ordena as metas (depois o prazo mais próximo). Só as de prioridade alta ou média geram o aviso informativo "não chega no prazo", em um assunto próprio ("Metas fora do prazo").
- **Sincronização:** a conta guarda nome, tipo e meta. Prazo, prioridade, plano e banco ficam no aparelho e são preservados ao trazer da conta, pela chave da caixinha, como já acontecia com o ícone.
- **Ícones novos** no mesmo traço do kit (1,8, cantos arredondados): saúde, negócio e equipamento, para os exemplos de sonhos do documento.
- **Defeito corrigido:** a linha do histórico da meta estourava em telas estreitas e com letra grande (valor e "Desfazer" no `trailing` do ListTile). Agora o valor encolhe.

## Evolução, fase F (27/11/2026): planejamento integrado

- **Estratégia inteligente:** é uma terceira opção. Bola de neve e avalanche continuam iguais às do `engine.js` 3.0.0.
  - O motor recebe um nível por dívida, calculado em `lib/domain/planning.dart`. Ele usa o mesmo laço de simulação: parcelas de todas primeiro, e o extra para a primeira da fila.
  - Ordem do extra:
    1. a dívida em que a parcela não cobre os juros do mês (o saldo cresce);
    2. a que tem proposta à vista com 30% de desconto ou mais, registrada em Negociar nos últimos 120 dias;
    3. a que acaba em até 2 meses com a sobra do plano (libera uma parcela);
    4. as de juros a partir de 5% ao mês;
    5. as demais, pela taxa;
    6. as sem taxa.

    Essencial continua antes em todas as estratégias.
  - **Atraso não muda a fila do extra.** A primeira versão punha as atrasadas na frente e, nos dados de exemplo, ficou R\$ 619,22 mais cara (quitava antes o financiamento a 1,8%). Como as parcelas de todas as dívidas já são pagas antes de qualquer extra, o atraso aparece no motivo ("pague a parcela do mês antes de qualquer extra"), não na fila. Um teste garante que, nos exemplos, a inteligente não custa mais que a avalanche.
  - **A regra do saldo que cresce também nasceu de um teste:** sem ela, um cartão a 12% com parcela menor que os juros crescia sem fim enquanto o extra ia para outra dívida.
  - **Só no aparelho:** a conta guarda bola de neve ou avalanche. Ao trazer da conta, a inteligente escolhida aqui é mantida.
- **Motivo de cada posição** aparece na ordem dos marcos, nas três estratégias (menor saldo, maior taxa ou o motivo da inteligente).
- **Replanejamento:**
  - Ao editar o orçamento, o "Antes e depois" compara disponível, margem, data de quitação, juros e se as metas cabem.
  - Se o plano passa do disponível, sugere o disponível. Se sobrou dinheiro, sugere somar a diferença ao plano (a pessoa pode preferir as metas). Se nem as parcelas mínimas cabem, sugere negociar.
  - Nada é aplicado sem tocar. Pagamentos registrados não mudam.
  - O Simular continua sendo o lugar dos cenários (bico, imprevisto, queda de renda), para não criar uma segunda versão dele.
- **Plano do salário:**
  - A renda prevista vem das receitas recorrentes do mês; sem elas, do orçamento.
  - Destinos: fixas (despesas recorrentes), parcelas do cartão (compras parceladas registradas), dívidas obrigatórias (parcelas), dia a dia (limites ou média), pagamento extra (plano menos parcelas), reserva e metas (contribuições ou a reserva do orçamento) e livre.
  - Se não cabe, a ordem de corte é livre, extra, metas e dia a dia, igual para o previsto e para o recebido. Fixas e parcelas nunca são cortadas; o que faltar aparece.
  - "Recebeu?" confirma a receita recorrente com o valor real, e o plano se ajusta à diferença.
  - Com vários recebimentos no mês, mostra quanto separar de cada um.
- **Previsão:**
  - Cada valor tem uma marca: real (saldo informado), confirmado (parcela com valor certo), previsto (recorrentes e plano) ou estimado (médias e limites).
  - 7 e 30 dias, por data: contas pendentes (as vencidas contam hoje), receitas futuras (receita atrasada não conta), parcelas pelo vencimento menos o pago no mês e o dia a dia. Mostra o dia em que o saldo pode ficar negativo. Compras no crédito só entram quando a fatura é paga, igual à fase C.
  - 3 e 12 meses: renda, fixas, parcelas do cartão, pagamentos pelo motor, metas, dia a dia, saldo das dívidas, marcos de quitação e de metas, e a reserva projetada. Sem contribuição nas metas, a reserva do orçamento alimenta a reserva de emergência, a mesma regra da linha "Reserva e metas" (incoerência vista no emulador e corrigida).
- **Saúde financeira:** sete itens com bem, atenção, precisa agir ou sem dados, uma frase-resumo e a etapa da seção 12.
  - Recuperação: há dívidas e atraso, renda comprometida acima de 30% ou algum problema.
  - Estabilidade: dívidas sob controle, ou reserva incompleta.
  - Conquista: sem dívidas e com reserva completa.

  A tela explica que as etapas convivem e que não é pontuação de crédito.
