# Quita · app nativo (Android e iOS)

App Flutter construído a partir do `Quita-Mobile-Design-Kit` (tokens, marca, ícones e as telas de `02-telas`). Telas nativas, sem WebView. O backend Java e a versão web ficam em `../quita_app`.

## Estado atual (evolução, fase F, 27/11/2026)

A evolução para assistente financeiro pessoal segue as fases de `docs/AUDITORIA-EVOLUCAO.md` (auditoria da fase A, com o que funciona, o que é parcial e o que depende de serviço externo).

| Área | Situação |
| --- | --- |
| Design system: tokens do kit, temas claro e escuro, Plus Jakarta Sans, ícones SVG do kit (traço 1,8), marca vetorial, ondas | Pronto |
| Casca: barra inferior fixa (Hoje, Dívidas, Plano, Orçamento, Mais), estado preservado por aba, subpáginas com seta de retorno, botão voltar do Android | Pronto |
| Splash, apresentação em 3 passos, escolha entre exemplos e dados próprios, configuração do mês | Pronto |
| Login: Authorization Code com PKCE no navegador do sistema (a senha nunca passa pelo app), sessão no armazenamento seguro (Keystore/Keychain), renovação automática do token, saída que revoga o token de renovação no provedor | Pronto quando o build recebe o provedor (ver Comandos). Sem configuração, a tela explica e o app segue no modo convidado |
| Orçamento com lançamentos: gasto, receita, transferência entre contas próprias e pagamento de fatura (os dois últimos fora do total); meio de pagamento; compra parcelada no crédito contando uma parcela por mês; divisão entre categorias; 11 categorias padrão de gasto e 3 de receita, mais as criadas pela pessoa; sugestão de categoria aprendida com as escolhas, sem mudar o histórico; limite mensal por categoria com ritmo do mês e mensagem de ajuda; recorrentes que só viram reais quando confirmados; comparação com a média dos meses anteriores; navegação entre meses; remover com desfazer | Pronto. Só no aparelho (a conta ainda não guarda lançamentos), mas entram na cópia dos dados e são preservados ao trazer da conta |
| Quanto posso gastar: contas com saldo informado (a da reserva pode ficar fora); saldo estimado pelos lançamentos registrados depois; disponível até o próximo recebimento descontando contas a pagar e recorrentes não confirmados (inclusive vencidos), parcelas de dívida, reserva planejada ainda não guardada e gastos do dia a dia (resto dos limites ou média); valor por dia; "E se eu gastar?" mostrando de onde sairia o que falta; cartão "Meu dinheiro hoje" na tela Hoje; recorrentes mensais, quinzenais, semanais e contas a pagar com data | Pronto. Renda prevista nunca conta como dinheiro: só marca até quando o saldo precisa durar |
| Avisos de prevenção: pode faltar dinheiro antes do recebimento (importante), limite em risco ou estourado, gasto acima da própria média, cobranças que se repetem (assinaturas e as ainda não cadastradas), parcelas que já comprometem os próximos meses, oportunidade realista de guardar (volta à média nas categorias flexíveis, até R$ 300); níveis importante, atenção e informativo; escolha de assuntos e nível; "Entendi" esconde até os números mudarem; notificação no celular uma vez por situação quando pode faltar dinheiro, sem valores | Pronto. Calculados no aparelho; a notificação usa a mesma permissão dos lembretes |
| Hoje, Dívidas (lista, filtros, detalhe, cadastro, edição, pagamento, correção de saldo, desfazer, exclusão), Plano, Orçamento | Pronto, com dados guardados no aparelho |
| Planejamento integrado: estratégia **Inteligente** além de bola de neve e avalanche (o extra vai primeiro para a dívida cujo saldo cresce porque a parcela não cobre os juros, depois para proposta à vista com 30% de desconto ou mais, vitória rápida em até 2 meses com a sobra do plano, juros de 5% ao mês ou mais e as demais pela taxa; atrasadas marcadas, com a parcela paga antes de qualquer extra); motivo de cada posição na ordem dos marcos, nas três estratégias; antes e depois ao editar o orçamento (disponível, margem, quitação, juros, metas) com sugestão de novo valor do plano; plano do salário (fixas, parcelas do cartão, dívidas obrigatórias, dia a dia, pagamento extra, reserva e metas, livre), confirmação do recebido e ajuste da diferença, renda semanal e quinzenal por recebimento; previsão de 7 e 30 dias (saldo projetado e o dia em que pode faltar) e de 3 e 12 meses (renda, contas, parcelas, dívidas pelo motor, metas, dia a dia, marcos de quitação e de metas, reserva), cada valor marcado como real, confirmado, previsto ou estimado; saúde financeira educativa (essenciais, renda comprometida, contas em dia, dívidas, reserva, renda, limites) com a etapa recuperação, estabilidade ou conquista, na tela Hoje e no Plano | Pronto. Calculado no aparelho. A inteligente existe só no app; a conta continua guardando bola de neve ou avalanche |
| Mais: Meu espaço (perfil, tema, modo discreto, apagar dados), Avisos, Conquistas, Ajuda | Pronto |
| Guardar: reserva de emergência com valor sugerido conforme a renda (3 meses de essenciais com renda fixa, 6 com variável, 4 sem dados; opções de 3, 4, 6 e 9 meses, a pessoa escolhe); metas e sonhos com valor desejado, prazo, prioridade, contribuição mensal planejada, banco onde o dinheiro fica e ícone (inclusive saúde, negócio e equipamento); valor por mês sugerido pelo prazo; situação da meta (no ritmo, fora do prazo, prazo vencido); com dívidas, comparação de quatro formas de usar o mesmo valor (tudo na meta, pequena quantia, metade, acelerar a quitação) com prazo da meta, data de quitação e juros, sugestão explicada e aplicação com confirmação; plano do mês das metas contra o que sobra e contra a reserva do orçamento; aviso informativo de meta fora do prazo; registrar valor guardado e retirada, histórico com desfazer, simulador de rendimento | Pronto. Guardado é só o registrado; o planejado aparece à parte. Atualizar pelo banco depende do Open Finance e está marcado como indisponível |
| Calendário: mês com setas, dia selecionado, marcadores de recebimento, vencimento e pagamento registrado, lista do dia, próximos vencimentos (atrasadas primeiro), peso das parcelas por semana | Pronto |
| Simular: atalhos (bico extra, pagamento extra, imprevisto, queda de renda), pagamento mensal, estratégia, eventos por mês e duração, comparação de prazo, juros e margem com gráfico, cenários guardados (até 20), aplicar valor mensal e estratégia com confirmação | Pronto. Nunca altera pagamentos ou saldos |
| Negociar: escolha da dívida, proposta à vista e parcelada, custo total contra a situação atual, juros implícitos, alerta quando a parcela não cabe, perguntas para levar, mensagem editável para copiar, histórico de propostas | Pronto. Nada é aceito nem enviado pelo app |
| Conexões: conta conectada ou modo convidado, Open Finance indisponível com explicação, nenhuma conta fictícia, atalhos para cadastro manual, copiar os dados e restaurar de uma cópia com revisão e aviso de dívidas com o mesmo nome | Pronto |
| Quita IA | **Indisponível** (precisa de serviço e consentimento). A página explica |
| Lembretes de vencimento: notificação local no dia, 1 ou 3 dias antes, às 9h; valores ocultos por padrão; pede permissão ao ligar; reagenda a cada mudança e depois de reiniciar o aparelho; não avisa o mês já pago; toque abre a dívida | Pronto (Android testado no emulador; iOS configurado, não compilado) |
| Exportar vencimentos em .ics (12 meses por dívida, valores só se escolher) pela folha de compartilhamento do sistema | Pronto |
| Abertura do sistema escura (Android 12+, Androids antigos e iOS), sem o círculo branco | Pronto |
| Conta: autorização de envio (consentimento `DATA_SYNC`, revogável), enviar os dados do aparelho com prévia (idempotente: repetir não duplica), trazer os dados da conta com prévia e confirmação, primeiro acesso com conta que já tem dados abre direto nas abas | Pronto. Sincronização manual, testada contra o backend e o Keycloak de teste |
| Sincronização automática, Drift/SQLite | Próximas fases |

O motor financeiro é o mesmo da versão web (`engine.js` 3.0.0), portado para Dart em `lib/domain/` com dinheiro em centavos inteiros.

## Requisitos

- Flutter 3.50 (stable). Nesta máquina: `~/development/flutter/bin` (fora do PATH).
- Android SDK 36 e plataforma 37 (o plugin de notificações exige `compileSdk` 37; o `targetSdk` continua o padrão do Flutter). Emulador usado nos testes: `engenheiro_api36` (Pixel 7, Android 16).
- iOS: só em macOS com Xcode, CocoaPods e conta Apple. Não compilado aqui.

## Comandos

```sh
export PATH=$HOME/development/flutter/bin:$PATH
flutter pub get
flutter analyze
flutter test                      # 147 testes (domínio, estado, lançamentos, dinheiro disponível, avisos, conta e telas)
flutter build apk --debug         # build/app/outputs/flutter-apk/app-debug.apk
flutter run                       # com um emulador ou aparelho conectado
# Com login e conta (provedor OIDC e API; http só é aceito para endereços locais, em build de depuração):
flutter build apk --debug --dart-define=QUITA_OIDC_ISSUER=https://login.exemplo/realms/quita \
  --dart-define=QUITA_OIDC_CLIENT_ID=quita-mobile --dart-define=QUITA_API_URL=https://api.exemplo
# Somente em macOS:
flutter build ios
```

## Estrutura

```
lib/
  main.dart
  app/        app.dart (raiz e AppScope), shell.dart (abas e navegação), theme.dart (tokens e temas)
  core/       money.dart (centavos, R$, leitura de valores)
  domain/     engine.dart (motor), model.dart (entidades, vencimentos, situação, avisos), reminders.dart (lembretes, .ics),
              ledger.dart (lançamentos, categorias, parcelas, recorrentes, limites, comparação, sugestão),
              cash.dart (contas, saldo estimado, próximo recebimento, comprometido, disponível, "e se eu gastar"),
              insights.dart (avisos de gastos e dinheiro, cobranças repetidas, parcelas futuras, preferências de aviso),
              savings.dart (caixinhas, projeção), calendar.dart (mês de caixa), decisions.dart (cenários, propostas)
  data/       app_state.dart (estado e persistência local, relógio injetável), reminders_service.dart (notificações e compartilhamento),
              account.dart (login OIDC, sessão, cliente da API), sync_mapping.dart (dados do aparelho ↔ formato da conta)
  shared/     widgets.dart (componentes do design system), chart.dart (gráfico com tabela equivalente)
  features/   entry, home, debts, plan, budget, money, save, calendar, simulate, negotiate, more, account
assets/       icons (34 SVG do kit), brand (marca e ondas), fonts (Plus Jakarta Sans, OFL)
test/         domain_test.dart, phase2_test.dart, reminders_test.dart, account_test.dart, ledger_test.dart, budget_screens_test.dart,
              cash_test.dart, money_screens_test.dart, insights_test.dart, alerts_screens_test.dart, app_test.dart
docs/         DECISOES.md, AUDITORIA-EVOLUCAO.md, evidencias/ (capturas no emulador)
```

## Testar o login no emulador (Keycloak de teste)

O realm de teste da versão web (`../quita_app/tests/e2e/oidc/realm-quita-teste.json`) tem o cliente `quita-mobile` (público, PKCE S256, retorno `br.com.quita.quita:/oauthredirect`) e as pessoas `ana` e `bruno`.

```sh
cd ../quita_app/backend
docker run -d --name quita-mobile-keycloak -p 127.0.0.1:8180:8080 -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin-somente-teste \
  -v "$PWD/../tests/e2e/oidc/realm-quita-teste.json:/opt/keycloak/data/import/realm.json:ro" quay.io/keycloak/keycloak:26.4.2 start-dev --import-realm
COMPOSE_PROJECT_NAME=quita-e2e COMPOSE_FILE=compose.yaml:../tests/e2e/oidc/compose.e2e.yaml DATABASE_PASSWORD=quita-e2e-senha docker compose up -d --wait postgres
mvn -q package -DskipTests
DATABASE_URL=jdbc:postgresql://127.0.0.1:55432/quita DATABASE_USERNAME=quita DATABASE_PASSWORD=quita-e2e-senha \
  OIDC_ISSUER_URI=http://127.0.0.1:8180/realms/quita PORT=8080 java -jar target/quita-api-1.0.0-SNAPSHOT.jar
# Em outro terminal: o emulador enxerga o 127.0.0.1 do computador
adb reverse tcp:8180 tcp:8180 && adb reverse tcp:8080 tcp:8080
cd ../../quita_mobile && flutter run --dart-define=QUITA_OIDC_ISSUER=http://127.0.0.1:8180/realms/quita \
  --dart-define=QUITA_OIDC_CLIENT_ID=quita-mobile --dart-define=QUITA_API_URL=http://127.0.0.1:8080
```

## Verificação (27/11/2026, nesta máquina)

| Verificação | Comando | Resultado |
| --- | --- | --- |
| Análise estática | `flutter analyze` | sem problemas |
| Motor: 22 cenários do `engine.test.cjs` portados | `flutter test test/domain_test.dart` | passaram |
| Fixtures do `VALIDACAO.md`: 4200 − 2300 − 250 = 1650 e margem 200; total 12180, mínimos 950, excedente 500; 1000/200 sem juros em 5 meses; dia 31 em fevereiro e ano bissexto; estratégias divergentes; plano inviável sem data | `flutter test test/domain_test.dart` | passaram |
| Fluxo de entrada, login indisponível, dados próprios, abas e Mais, pagamento com desfazer e persistência, modo discreto, 360 dp sem estouro | `flutter test test/app_test.dart` | 7 passaram |
| Guardar, calendário, simular, negociar e cópia dos dados: projeção, meta, retirada acima do registrado recusada, desfazer por reversão, fevereiro e ano bissexto no calendário, pagamento revertido some, atalhos viram ajustes do motor, aplicar muda só valor mensal e estratégia, limite de 20 cenários, parcela que não cabe, juros implícitos, mensagem, exportar e restaurar com duplicadas, arquivo da fase 1 ainda carrega | `flutter test test/phase2_test.dart` | 15 passaram |
| As cinco telas de Mais em 360 dp sem estouro e sem botão "Conectar"; simular com confirmação; alerta de parcela no negociar; barra de progresso pinta a fração | `flutter test test/app_test.dart` | 11 passaram |
| Lembretes e .ics: desligado não agenda; 1 dia antes às 9h; pula vencimento passado e mês já pago; valores ocultos por padrão; dia 31 em fevereiro; limite de 60; permissão negada mantém desligado; reagenda em mudanças e ao abrir; .ics com 45 eventos, datas válidas e linhas de até 75 bytes; toque no aviso abre a dívida | `flutter test test/reminders_test.dart` | 11 passaram |
| No emulador: pedido de permissão do Android, 24 alarmes agendados (`dumpsys alarm`, primeiro em 09/12/2026 9h); relógio adiantado para 09/12 e o aviso "Financiamento Caixa vence amanhã" apareceu sem valores; o toque abriu a dívida na aba Dívidas; exportar abriu a folha de compartilhamento com `quita-vencimentos.ics`. Relógio devolvido ao automático | manual, `adb` | funcionou; capturas 13 a 16 |
| Conta: http só local e https sempre; nome e e-mail do id_token; sessão no armazenamento seguro e Bearer nas chamadas; renovação antes de expirar; 401 encerra a sessão local; erros do servidor e sem rede com mensagem clara; cancelar o login não muda nada; enviar duas vezes não duplica e não leva pagamentos desfeitos nem datas futuras; exportação vira cópia local fiel; formato desconhecido recusado; primeiro acesso com conta cheia ou vazia; entrar por Conexões mantém a tela; revogação do token ao sair | `flutter test test/account_test.dart` | 15 passaram |
| No emulador, contra o backend e o Keycloak de teste: login no navegador do sistema e volta ao app; autorização de envio gravada; envio de 4 dívidas, orçamento, 3 caixinhas e 4 registros (conferido no PostgreSQL); segundo envio responde "A conta já tem tudo"; trazer da conta repõe o total de R$ 12.180,00; sair encerra a sessão no Keycloak e revoga a sessão offline | manual, `adb` e API de administração do Keycloak | funcionou; capturas 17 a 21 |
| Lançamentos: transferência e fatura fora do gasto; parcelas por mês com o resto na primeira; divisão parcelada; pagamento de dívida em "Dívidas" sem os desfeitos; removido não conta; recorrente pendente até confirmar; limite em 80%, ritmo depois do 5º dia, estouro, mês fechado; média só de meses com registro; sugestão sem acento e por primeira palavra, sem trocar receita por gasto; validações; parcelas só no crédito; correção ensina sem mudar o histórico; categoria padrão e em uso não sai; arquivo da versão 2 abre; cópia antiga não apaga lançamentos; trazer da conta preserva; exemplo sem datas futuras; 6.000 lançamentos (1,3 MB) salvam em cerca de 25 ms, carregam em cerca de 30 ms e a comparação de 4 meses leva cerca de 10 ms | `flutter test test/ledger_test.dart` | 23 passaram |
| Telas do orçamento: 360 dp sem estouro, aviso de limite, mês anterior; registrar com categoria sugerida; transferência sem categoria; confirmar recorrente; mudar limite, remover e desfazer | `flutter test test/budget_screens_test.dart` | 5 passaram |
| No emulador: dados da versão 2 abriram com lançamentos vazios; gasto registrado entrou no total e na categoria; com os exemplos, aviso "Você já usou 91% do limite de alimentação", categorias com limite, recorrentes a confirmar, comparação, lista do mês com parcela 3 de 6 e transferência fora do total | manual, `adb` | funcionou; capturas 22 a 26 |
| Dinheiro disponível: ajuste do saldo por débito, Pix, fatura, receita e pagamento de dívida registrados depois (crédito e transferência não mudam); conta paga antes do saldo informado e confirmada depois não desconta de novo; conta fora do disponível; quinzenal, semanal (sextas), uma vez e fevereiro; confirmações por ordem; próximo recebimento (mês seguinte, semanal no mesmo dia, dia do orçamento, renda variável sem data); contas vencidas e as anteriores ao salário, sem as posteriores; parcelas atrasada, por vencer e do mês seguinte; reserva menos o guardado; dia a dia pelos limites e pela média; "e se eu gastar" na ordem dia a dia, reserva, contas; atualizar saldo zera o ajuste; persistência | `flutter test test/cash_test.dart` | 21 passaram |
| Telas: Meu dinheiro hoje e a página em 360 dp; "e se eu gastar" que cabe e que não cabe; sem saldo, informar e ver o cálculo até o dia do salário | `flutter test test/money_screens_test.dart` | 3 passaram |
| No emulador: convite na tela Hoje; saldo de R$ 2.950,00 informado pela folha; disponível R$ 311,77 até 05/12 (R$ 38,97 por dia) com aluguel, parcelas atrasadas, streaming, parcela do dia 28 e o dia a dia; ao confirmar o aluguel pago em 10/11, o saldo continuou R$ 2.950,00 e o disponível foi a R$ 1.511,77 | manual, `adb` | funcionou; capturas 27 a 30 |
| Avisos: falta de dinheiro com assinatura em faixas; limite e acima da média sem repetir; base mínima de 2 meses; parcela antiga não é "acima do normal"; cobrança repetida com valor fixo uma vez por mês (mercado e cinema variando não contam; já recorrente não conta); aviso só com 2 cobranças ou mais; parcelas futuras por mês e nível pela parte da renda; economia até R$ 300 e nunca quando falta dinheiro; Entendi volta quando a falta aumenta; assunto e nível filtram; notificação uma vez, sem valores, só com lembretes ligados; preferências persistem | `flutter test test/insights_test.dart` | 13 passaram |
| Tela de avisos e de escolhas em 360 dp; Entendi; Só importantes; desligar assunto; mostrar de novo | `flutter test test/alerts_screens_test.dart` | 1 passou |
| No emulador: avisos com nível e assunto (atrasos importantes, limite de alimentação em atenção, compras acima do normal, cobranças repetidas); saldo reduzido para R$ 100,00 mostrou "Pode faltar R$ 1.338,23"; a notificação foi agendada para 17h38 sem valores, chegou com o relógio adiantado e abriu "Quanto posso gastar?". Relógio devolvido ao automático | manual, `adb` | funcionou; capturas 31 a 34 |
| Metas: R\$ 5.000 em 10 meses dá R\$ 500 por mês; arredonda para cima em reais; estados no ritmo, fora do prazo, sem plano, vencido, alcançado; planejado não entra no guardado; reserva de 3 meses com renda parecida (R\$ 6.000 sobre R\$ 2.000, como no documento), 6 com renda que varia, 4 sem dados; semanal conta como variável; sem essenciais usa a média gasta; guardar ou quitar soma sempre o mesmo valor, quitar antes reduz juros e prazo, a meta começa depois da quitação; sugestões (dívida cara, reserva pequena, mínimos sem cobertura); aplicar muda só a contribuição e o plano; aviso informativo e assinatura; prazo, prioridade, plano e banco sobrevivem ao salvar e ao trazer da conta; cópia antiga abre | `flutter test test/goals_test.dart` | 12 passaram |
| Telas de Guardar em 360 dp: guardado separado do planejado, plano do mês, meta fora do prazo, guardar ou quitar com confirmação; nova meta com prioridade alta e banco | `flutter test test/goals_screens_test.dart` | 2 passaram |
| No emulador: metas antigas abriram sem prazo nem plano; editar "Viagem" com prazo jul/2027 sugeriu R\$ 88,00 por mês (R\$ 700 em 8 meses); com R\$ 75,00 a tela mostrou "chega em ago/2027, depois do prazo"; "guardar ou quitar" comparou as quatro formas e sugeriu acelerar a quitação (cartão a 9,5% ao mês); aplicar levou o plano de R\$ 1.450,00 para R\$ 1.525,00 e o Plano passou a mostrar 10 meses e R\$ 2.808,75 de juros (R\$ 222,10 a menos, como a comparação dizia) | manual, `adb` | funcionou; capturas 35 a 39 |
| Planejamento: ordem da inteligente com motivos, saldo que cresce antes (sem a regra, um cartão a 12% crescia sem fim), atraso explicado sem quitar a dívida barata antes, desconto antigo ou pequeno ignorado, inteligente nunca mais cara que a avalanche nos exemplos; antes e depois com renda menor (sugere o disponível), maior (sugere somar a diferença), parcelas e metas que deixam de caber; plano do salário com o exemplo do documento (R\$ 3.000: fixas 1.500, variáveis 650, dívidas 400, reserva 100, livre 350), recebido menor cortando livre, extra, metas e dia a dia, falta quando nem as fixas cabem, renda semanal com 5 sextas; previsão de 7 dias com o dia em que falta e as marcas de certeza, salário fora dos 7 dias e dentro dos 30, 12 meses com quitação, meta alcançada e reserva limitada à meta e alimentada pelo orçamento quando as metas não têm contribuição; saúde e etapas | `flutter test test/planning_test.dart` | 14 passaram |
| Telas de planejamento em 360 dp: três estratégias e motivos; previsão nas quatro janelas; plano do salário nos dois meses; saúde; antes e depois no orçamento com o plano sugerido salvo | `flutter test test/planning_screens_test.dart` | 2 passaram |
| No emulador: Plano com as três estratégias; a primeira versão da inteligente saiu R\$ 619,22 mais cara (quitava primeiro as atrasadas, inclusive o financiamento a 1,8%) e foi corrigida, ficando igual às outras nesses dados; motivos por dívida; previsão de 7 dias com saldo real de R\$ 100,00, parcelas atrasadas confirmadas e falta a partir de hoje; 12 meses com as quatro quitações até ago/2027; plano do salário de novembro com o aviso de que os destinos passavam R\$ 14,90 da renda (antes da correção o extra aparecia riscado sem diferença no recebido); saúde "precisa de atenção", etapa recuperação, 4 contas vencidas iguais às da previsão; orçamento com renda de R\$ 3.800 mostrou antes e depois e sugeriu R\$ 1.250 no plano (quitação de ago/2027 para nov/2027, juros de R\$ 2.808,75 para R\$ 3.908,49); fechado sem salvar | manual, `adb` | funcionou; capturas 40 a 47 |
| APK de depuração instalado e aberto no emulador Android 16 (escuro) | `flutter build apk --debug` + `adb install` | funcionou; capturas 01 a 16 em `docs/evidencias/` |

## O que não foi verificado

- Envio dos lançamentos para a conta (o backend ainda não tem essas tabelas).
- iOS (precisa de macOS e Xcode), inclusive o retorno do login pelo esquema `br.com.quita.quita`.
- Login contra um provedor de produção (https) e com Google ou Apple.
- APK/AAB de release assinado, publicação nas lojas.
- Tema claro e fonte grande do sistema no emulador (o tema claro está coberto só pelos testes de widget).
- Leitor de tela real (TalkBack, VoiceOver).
- Comparação lado a lado com as imagens do kit e aprovação humana.
