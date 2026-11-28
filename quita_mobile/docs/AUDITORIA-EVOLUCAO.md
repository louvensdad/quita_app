# Auditoria para a evolução "Assistente Financeiro Pessoal" (Fase A)

Data: 27/11/2026. Base: código em `quita_mobile/` (Flutter), `quita_app/` (web Angular e backend Java), testes e verificação no emulador Android 16.

Esta auditoria compara o documento de evolução com o que existe de fato. "Funcionando" quer dizer que há código, teste automatizado e verificação no emulador. Nada aqui foi declarado pronto só por existir uma tela no kit.

## 1. Estado técnico

| Item | Situação |
| --- | --- |
| Tecnologia | Flutter 3.50, Material vindo do pacote `material_ui`, telas nativas, sem WebView |
| Navegação | Barra inferior fixa Hoje, Dívidas, Plano, Orçamento, Mais; estado por aba; subpáginas com retorno; botão voltar do Android |
| Persistência | Um documento JSON versionado (`version: 2`) no `SharedPreferences`, com migração da versão 1. Não há banco SQLite (Drift está listado como próxima fase) |
| Dinheiro | Centavos inteiros em todo o domínio |
| Motor financeiro | `engine.js` 3.0.0 portado para Dart (`lib/domain/engine.dart`); 22 cenários do teste original passam |
| Testes | 86 automatizados (domínio, fase 2, lembretes, conta, telas); `flutter analyze` sem problemas |
| Plataformas | Android verificado no emulador; iOS configurado, nunca compilado (precisa de macOS) |
| Backend | Java 21, Spring, PostgreSQL com 6 migrações: usuário, orçamento, dívida, pagamento, ajuste de saldo, versão de plano, cenário, consentimento, conexão, webhook, caixinhas, auditoria |

## 2. Funcionalidades

### Funcionando

| Funcionalidade | Onde |
| --- | --- |
| Cadastro, edição, exclusão de dívidas; pagamento registrado; correção de saldo; desfazer por reversão (histórico preservado) | Dívidas |
| Situação da dívida (em dia, atrasada, quitada) pelo vencimento e pelos pagamentos do mês | `model.dart` |
| Plano de quitação com bola de neve e avalanche, data prevista, juros, dívidas essenciais primeiro | Plano |
| Orçamento mensal resumido: renda, essenciais (um único valor), reserva, valor do plano, dia do recebimento; disponível e margem | Orçamento |
| Avisos calculados no aparelho: parcelas que não cabem, plano acima do disponível, taxa desconhecida, juros acima da parcela, atrasos, vencimentos em 7 dias, saldo sem confirmação | Avisos, Hoje |
| Guardar: reserva com meta sugerida (3 a 6 meses do essencial), caixinhas com meta e ícone, registro de valor guardado e retirada, projeção, simulador de rendimento | Mais › Guardar |
| Calendário do mês, próximos vencimentos, lembretes por notificação, exportação `.ics` | Mais › Calendário |
| Simular cenários (renda extra, gasto inesperado, queda de renda) e aplicar com confirmação | Mais › Simular |
| Negociar: comparação de proposta à vista e parcelada | Mais › Negociar |
| Conta (OIDC com PKCE), envio e recebimento manual dos dados com prévia, consentimento revogável | Mais › Conexões |
| Copiar e restaurar os dados do aparelho | Mais › Conexões |
| Modo discreto, tema claro e escuro, conquistas, ajuda | Mais |

### Parcialmente implementadas

| Funcionalidade | O que existe | O que falta |
| --- | --- | --- |
| Orçamento | Totais mensais digitados | Lançamentos, categorias, limites, gastos recorrentes, comparação entre meses |
| "Disponível" | `renda − essenciais − reserva`, mensal | Saldo real, contas já pagas e a vencer, gastos variáveis, janela até o próximo recebimento |
| Renda | Um valor mensal e um dia | Frequência semanal, quinzenal e variável; confirmação do recebido contra o previsto |
| Guardar | Caixinhas com meta | Prazo, prioridade, contribuição mensal planejada, banco onde o dinheiro está, efeito das metas sobre o plano de dívidas |
| Avisos | Regras sobre dívidas e orçamento | Regras sobre gastos (ritmo por categoria, acima da média, recorrentes, parcelados, falta de dinheiro), níveis escolhidos pelo usuário, controle de repetição |
| Simular | Eventos sobre o valor mensal do plano | Ligação com orçamento por categoria, metas e previsão de 7 dias a 12 meses |
| Explicação do plano | No backend: `/api/v1/explanations`, com todo número vindo do motor e a IA marcada como indisponível | Não está ligada ao app nativo |

### Planejadas (não existem em código)

- Lançamentos de receita e despesa, categorias, divisão entre categorias, aprendizado de classificação (seção 2).
- Card "Meu Dinheiro Hoje" com saldo conhecido, comprometido e disponível estimado (seções 3 e 11).
- Planejamento do próximo salário (seção 7).
- Previsões de 7 dias, 30 dias, 3 meses e 12 meses separando confirmado e estimado (seção 8).
- Indicador educativo de saúde financeira (seção 10).
- Estratégia "Inteligente": **não existia**. O documento pedia para preservá-la, mas o app, a web e o backend só tinham bola de neve e avalanche. Foi criada no app na Fase F (ver DECISOES); a web e o backend continuam com as duas.
- Etapas Recuperação, Estabilidade e Conquista (seção 12).

### Bloqueadas por serviços externos

| Funcionalidade | Bloqueio | Situação no código |
| --- | --- | --- |
| Open Finance (importar movimentações e saldos) | Fornecedor autorizado pelo Banco Central, contrato, credenciais | Backend tem a interface `ConnectionProvider`, tabelas de conexão e webhook, e nenhuma implementação. O app diz "Indisponível" e não mostra bancos falsos |
| Quita IA (conversa) | Serviço de IA contratado e configurado, consentimento | Tela "Indisponível" no app; backend devolve `assistant.available = false` |
| Login com Google e Apple | Configuração no provedor e aprovação das lojas | Não exibido |
| Publicação nas lojas, iOS | Conta Apple, macOS com Xcode, assinatura de release | Não feito |

## 3. Comparação com os critérios de pronto (seção 15)

| Critério | Hoje |
| --- | --- |
| 1. Registrar receitas e gastos e acompanhar o orçamento | Não: só totais mensais |
| 2. Classificar e corrigir movimentações | Não |
| 3. Transferência própria e fatura de cartão sem duplicar | Não se aplica ainda (não há lançamentos). Pagamento de dívida já não é contado como gasto |
| 4. Disponível considera obrigações futuras e renda confirmada | Parcial: considera parcelas e reserva, não contas a vencer nem renda confirmada |
| 5. Alertas sobre riscos reais, sem inventar | Sim para dívidas; não há alertas de gastos |
| 6. Mudança de renda e despesas atualiza projeções | Sim para o plano de dívidas |
| 7. Reservas e metas como planejamento, nunca depósito | Sim ("Registrar valor guardado", nada é movido) |
| 8. Motor de dívidas continua funcionando | Sim, coberto por testes |
| 9. IA explica números calculados e diz quando faltam dados | IA indisponível; a explicação do backend segue essa regra |
| 10. Dados protegidos e sob controle do usuário | Dados no aparelho; envio só com consentimento; sessão no armazenamento seguro; token revogado ao sair. Os dados locais não são criptografados à parte (dependem da proteção do sistema) |
| 11. Telas existentes funcionando com o design aprovado | Sim |
| 12. Externos indisponíveis identificados | Sim (Open Finance, IA) |

## 4. Riscos e decisões para as próximas fases

1. **Persistência.** Lançamentos crescem todo mês. Um documento JSON aguenta alguns milhares de registros sem problema perceptível. A troca para SQLite (Drift) só será feita quando uma medição mostrar necessidade, como pede a seção 13. A Fase B mede o tempo de salvar e carregar com volume grande.
2. **Sincronização.** O backend não tem tabela de lançamentos nem de categorias. Na Fase B os lançamentos ficam no aparelho e entram na cópia de dados. "Trazer dados da conta" precisa **preservar** os lançamentos locais, senão os apagaria. Enviar à conta exige uma migração nova no backend e fica para depois, com decisão explícita.
3. **Contagem dupla.** Pagamento de dívida já é um registro próprio (`Movement`). Lançamentos não devem repeti-lo: os pagamentos de dívida entram no resumo do mês como categoria "Dívidas", lidos dos registros existentes. Transferência entre contas próprias e pagamento de fatura são tipos que não contam como gasto. Compra no crédito conta como gasto na data da compra, e parcelada conta a parcela em cada mês.
4. **Real, planejado e projetado** (seção 13) precisam aparecer separados em toda tela nova. Hoje o app já separa "Disponível no orçamento" de saldo bancário ("Não é saldo bancário").
5. **Nomes.** Os módulos, rotas e entidades existentes não serão renomeados.

## 5. Plano das fases

| Fase | Entrega | Depende de |
| --- | --- | --- |
| B. Orçamento | Lançamentos (gasto, receita, transferência própria, pagamento de fatura), meio de pagamento, categorias padrão e personalizadas, divisão entre categorias, sugestão aprendida com correções, compras parceladas, gastos recorrentes confirmados mês a mês, limites por categoria com ritmo do mês, comparação com a média dos 3 meses anteriores | nada externo |
| C. Dinheiro disponível | Saldos informados por conta, card "Meu Dinheiro Hoje" (saldo conhecido, comprometido, disponível estimado), cálculo até o próximo recebimento, renda semanal, quinzenal e variável | B |
| D. Alertas | Ritmo por categoria, gasto acima da média, falta de dinheiro antes do recebimento, recorrentes, parcelados; níveis informativo, atenção e importante; escolha de quais receber; sem repetição sem informação nova | B, C |
| E. Reserva e sonhos | Prazo, prioridade, contribuição planejada e banco em cada meta; meta sugerida pelo prazo; efeito sobre o plano de dívidas | C |
| F. Planejamento integrado | Estratégia "Inteligente" explicada, replanejamento com comparação antes e depois, previsão de 7 dias a 12 meses, planejamento do próximo salário, saúde financeira | B a E |
| G. IA | Ligada ao motor e aos dados autorizados, só explica números calculados | serviço de IA contratado |
| H. Open Finance | Implementação de `ConnectionProvider`, importação com deduplicação e categorização | fornecedor contratado |
| I. Qualidade | Testes de integração, segurança, iOS, aparelhos reais | Mac, contas das lojas |

As fases B a F não dependem de serviço externo e podem ser feitas e verificadas nesta máquina.

## Andamento

| Fase | Situação |
| --- | --- |
| A. Auditoria | Feita (este documento) |
| B. Orçamento | Feita em 27/11/2026: lançamentos, categorias, divisão, parcelas, recorrentes, limites, comparação, sugestão aprendida. 28 testes novos e verificação no emulador (capturas 22 a 26). Critérios 1, 2 e 3 da seção 15 atendidos no aparelho; o envio à conta fica pendente |
| C. Dinheiro disponível | Feita em 27/11/2026: contas com saldo informado, saldo estimado, disponível até o próximo recebimento, "e se eu gastar", Meu dinheiro hoje, renda semanal, quinzenal e variável, contas a pagar. 24 testes novos e verificação no emulador (capturas 27 a 30). Critério 4 da seção 15 atendido |
| D. Alertas e prevenção | Feita em 27/11/2026: falta de dinheiro, limites, acima do normal, cobranças repetidas, parcelados, oportunidade de economizar; níveis, assuntos, "Entendi" sem repetição; notificação do importante. 14 testes novos e verificação no emulador (capturas 31 a 34). Critério 5 da seção 15 atendido |
| E. Reserva e sonhos | Feita em 27/11/2026: reserva sugerida conforme a renda, metas com prazo, prioridade, contribuição planejada e banco, valor por mês pelo prazo, guardar ou quitar com efeito no plano de dívidas, aviso de meta fora do prazo. 14 testes novos e verificação no emulador (capturas 35 a 39). Critério 7 da seção 15 mantido; seções 6.1 a 6.3 atendidas, exceto a atualização automática pelo banco (depende da fase H) |
| F. Planejamento integrado | Feita em 27/11/2026: estratégia inteligente explicada, motivo de cada posição, antes e depois ao mudar o orçamento, plano do salário com confirmação do recebido, previsão de 7 dias a 12 meses com real, confirmado, previsto e estimado, saúde financeira e etapas. 16 testes novos e verificação no emulador (capturas 40 a 47). Critério 6 da seção 15 atendido; critério 8 mantido (bola de neve e avalanche inalteradas, 22 cenários do motor passando) |
| G a I | Não iniciadas; dependem de serviço de IA, fornecedor de Open Finance, Mac e contas das lojas |
