# Quita

Workspace de implementação baseado no `Quita-Cerebro-de-Implementacao`.

## Estrutura atual

- `dist/`: demonstração estática original da Fase 0, preservada sem alterações.
- `src/`, `angular.json`, `package.json`: frontend de produção em Angular 22, com as dez telas, splash, apresentação, tela de login OIDC e o visual do Quita Mobile Design Kit.
- `backend/`: API Spring Boot 4.1.2 em Java 21, todas as rotas do contrato `/api/v1`, esquema PostgreSQL/Flyway (migrações V1 a V6) e validação JWT OIDC.
- `openapi/openapi.yaml`: contrato `/api/v1` (43 operações, todas implementadas).
- `tests/`: testes Node do motor de referência e testes de navegador em `tests/e2e/`.
- `documentacao/tokens.*`: tokens de design do pacote original. `documentacao/tokens-design-kit.json` é a cópia dos tokens do Quita Mobile Design Kit, que passam a valer na interface.
- `public/brand/`: marca vetorial e ondas decorativas do design kit.

A tela Angular traz as visões Hoje, Dívidas, Plano, Simulador, Negociar, Calendário, Orçamento, Contas e conexões e Meu espaço, com navegação móvel de cinco abas (Hoje, Dívidas, Plano, Orçamento, Mais). Mais abre Guardar, Calendário, Simular, Negociar, Conexões e Meu espaço. Com sessão OIDC ativa, a lista e a criação de dívidas usam a API e ficam vinculadas à conta; sem sessão, os dados ficam salvos neste navegador na chave `quita-v3`. O orçamento separa renda, despesas essenciais e reserva, calcula o disponível e grava com ETag para evitar sobrescrita concorrente. Sem sessão, o orçamento fica salvo neste navegador. Pagamentos manuais podem ser registrados, listados e revertidos no histórico da conta. O registro não altera saldo e não prova pagamento ao credor. A comparação entre bola de neve e avalanche usa os mesmos dados e orçamento, com a prioridade essencial aplicada nas duas estratégias. O simulador compara uma projeção base com hipóteses de valor mensal, extra imediato e imprevisto no primeiro mês sem gravar alterações. Com sessão, a simulação chama a API em centavos inteiros; sem sessão, é calculada no navegador sem envio de dados. Se a API de simulação não responder, a tela usa o mesmo motor `engine.js` da demonstração verificada e avisa que o resultado foi calculado localmente. O backend expõe todas as operações de `openapi/openapi.yaml`: perfil (`/me`), orçamento, dívidas (incluindo `PATCH`, confirmação de saldo e arquivamento), pagamentos e ajustes de saldo com reversão, planos (simulação, mês apertado, taxa implícita, diagnóstico, versões salvas e plano atual), cenários, comparação de ofertas, consentimentos, exportação/importação/exclusão LGPD, conexões, webhooks e explicações. O dono das operações de perfil, orçamento, dívida e pagamento é derivado do `sub` do JWT validado, e as consultas filtram pelo dono. `DELETE` arquiva a dívida. Pagamentos manuais são idempotentes e registrados apenas no histórico, não atualizam o saldo. Reversões criam um segundo evento ligado ao original. Erros de validação, autenticação e API usam o envelope padronizado com `correlation_id`.

O login OIDC do navegador usa Authorization Code com PKCE pela biblioteca `oidc-client-ts`. Os tokens e o estado do fluxo ficam em `sessionStorage` e não são persistidos em `localStorage`; a renovação silenciosa está desligada. Sem configuração OIDC, a aplicação informa que o login não está configurado e mantém a demonstração local. Com sessão, a edição de dívidas (`PATCH` com `If-Match`), a confirmação de saldo, os planos e cenários salvos e a exportação/exclusão LGPD usam o backend. Calendário e status de contas/conexões estão implementados com os limites descritos nesta documentação; não há integração Open Finance.

## Executar a demonstração local existente

```sh
python3 -m http.server 8000 --directory dist
```

Abra `http://localhost:8000`.

## Publicar com Docker em aicodebase.com.br

No servidor, a partir de `quita_app/`:

```sh
cp deploy/production.env.example .env
cp public/oidc-config.json deploy/oidc-config.production.json
```

Preencha `DATABASE_PASSWORD` com uma senha forte e `OIDC_ISSUER_URI` com o endereço do provedor de login. No JSON, preencha `issuer` com esse mesmo endereço e `clientId` com o ID do cliente público com PKCE. Cadastre `https://aicodebase.com.br/` no provedor como endereço de retorno do login e do logout. Os dois arquivos locais de configuração ficam fora do Git.

Aponte o domínio para o IP público do servidor. Com as portas TCP 80 e 443 livres e acessíveis, o Caddy emite o certificado e redireciona HTTP para HTTPS. Se o servidor já tiver um proxy nessas portas, configure `QUITA_SITE=http://aicodebase.com.br`, `QUITA_HTTP_BIND=127.0.0.1:18080` e `QUITA_HTTPS_BIND=127.0.0.1:18443`. Nesse caso, configure o proxy que atende o domínio para gerenciar o HTTPS e encaminhar para `http://127.0.0.1:18080` preservando o cabeçalho Host.

```sh
docker compose -f compose.prod.yaml config --quiet
docker compose -f compose.prod.yaml up -d --build
docker compose -f compose.prod.yaml ps
curl --fail --retry 10 --retry-all-errors https://aicodebase.com.br/actuator/health
curl --fail --silent --show-error -o /dev/null https://aicodebase.com.br/
```

O Angular e a API usam o mesmo domínio. O PostgreSQL fica na rede do Docker e guarda os dados em um volume. Use o mesmo nome de projeto Compose ao atualizar para reutilizar o volume.

## Desenvolvimento Angular

Requer Node 22.22.3 (ou 24.15+) e npm; versões anteriores são recusadas pelo Angular CLI 22.

```sh
npm install
npm start
```

A aplicação abre em `http://localhost:4200`. O proxy de desenvolvimento encaminha `/api` para `http://localhost:8080`.

Configure `public/oidc-config.json` com o issuer e client ID do provedor antes de habilitar o login. O valor `redirectUri` vazio usa a origem atual com `/` (em desenvolvimento: `http://localhost:4200/`); `postLogoutRedirectUri` usa o mesmo endereço. Registre os dois endereços como redirect URI e post-logout redirect URI no cliente OIDC. O cliente deve ser público, sem client secret no navegador, e permitir Authorization Code com PKCE. `issuer` deve corresponder ao issuer de descoberta configurado no backend (`OIDC_ISSUER_URI`).

## API e PostgreSQL

Requer Java 21, Maven e Docker. Configure as variáveis de `backend/.env.example`, incluindo `OIDC_ISSUER_URI` de um provedor OIDC real. O backend valida tokens JWT, mas não fornece login nem cadastro de cliente.

```sh
cd backend
docker compose up -d postgres
mvn spring-boot:run
```

O endpoint `POST /api/v1/plans/preview` exige bearer token válido e aceita `budgetCents`, `balanceCents`, `minimumCents`, `extraCents` e `shockCents` como inteiros. Taxas são percentuais mensais, e `null` continua desconhecida. Uma hipótese só é aplicada quando `unknownRate` é enviada. A simulação não grava plano nem pagamento.

## Situação de aceite (27/11/2026, conferida contra o cérebro de implementação e o Quita Mobile Design Kit)

Tudo abaixo foi executado nesta máquina.

| Verificação | Como reproduzir | Resultado |
| --- | --- | --- |
| Motor, modelo, armazenamento, sincronia e contraste AA | `node tests/<arquivo>.test.cjs` | 22 + 18 + 5 + 58 pares, todos passaram (27/11/2026) |
| Backend com PostgreSQL 18 real (Testcontainers) | `cd backend && mvn test` | 66 testes passaram (27/11/2026) |
| Build de produção | `npm run build` (Node 22.22.3+) | passou |
| Fluxos no Chrome: migração v2→v3, diálogos, pagamento e desfazer, persistência, tema, modo discreto, ICS, service worker e offline | servir `dist/quita-web/browser` em `127.0.0.1:8123` e `node tests/e2e/fluxos.mjs <perfil>` | 27 verificações passaram |
| Apresentação, login sem provedor, introdução em passos, paleta Ctrl K, axe-core WCAG 2.1 AA nas 10 telas (claro e escuro), texto mínimo, alvos de toque, PWA instalável segundo o Chrome | `node tests/e2e/introducao-paleta-a11y.mjs <perfil> <axe.min.js>` | 38 verificações passaram (27/11/2026) |
| OIDC real (Keycloak, Authorization Code + PKCE S256), API, PostgreSQL, isolamento entre usuários, consentimento e importação, exclusão LGPD, backup e restauração, logs sem dados sensíveis | `tests/e2e/oidc/rodar.sh` (com a porta 8180 ocupada: `KC_PORT=8181 tests/e2e/oidc/rodar.sh`) | 59 verificações passaram (27/11/2026); contagens iguais após restaurar |
| Comparação com `04-telas` (1360 px, 390 px e escuro) | screenshots do Chrome headless | as 9 telas com a mesma estrutura e os mesmos números das imagens (antes do design kit) |
| Telas no visual do design kit (390 e 360 px, claro e escuro) | screenshots do Chrome headless em `../evidencias-design-kit/` | sem estouro de largura; a fidelidade às imagens do kit ainda depende de revisão humana |

### Conexões, webhooks e explicações (contrato completo)

Todas as rotas do contrato `/api/v1` estão implementadas.

- `GET /connections`: devolve os provedores configurados e as conexões com o estado real. Um "conectado" com mais de 24 horas aparece como desatualizado; um consentimento vencido aparece como expirado.
- `POST /connections/consent`: inicia o consentimento no ambiente do provedor. Sem provedor configurado, responde 503.
- `DELETE /connections/{id}`: revoga no provedor. Eventos posteriores não reativam a conexão.
- `POST /webhooks/{provider}`: exige assinatura do provedor e evento com até 10 minutos. Cada evento é processado uma vez só, e um evento mais velho não sobrescreve um estado mais novo.
- `POST /explanations`: explica o plano com as dívidas da conta, usando só números que saem do motor. A resposta informa que o assistente de IA não está configurado.

Nenhum provedor de Open Finance acompanha o pacote, porque isso exige contrato, credenciais e ambiente. A integração entra implementando `ConnectionProvider` (`backend/src/main/java/br/com/quita/connections`). O ciclo foi testado com um provedor fictício que existe só em `ConnectionsIntegrationTest`. A tela Conexões mostra o estado vindo do servidor e só oferece "Conectar" quando há um provedor de verdade configurado.

### Backup e restauração

- `backend/scripts/backup.sh [pasta]`: gera um `pg_dump` no formato custom e um `.sha256`. O arquivo fica com permissão 600 e é validado com `pg_restore --list` antes de o script declarar sucesso.
- `backend/scripts/restore.sh <arquivo> [banco]`: confere o checksum e restaura sempre num banco novo, recusando o banco em uso. No fim imprime a contagem por tabela.
- O backend sobe no banco restaurado e o Flyway valida o esquema.
- O backup contém dados pessoais e financeiros. Guarde-o cifrado.

### Correções da revisão tela a tela (19/11/2026)

- **Orçamento:** os ícones dos avisos apareciam gigantes e empurravam a tela para fora. O seletor `.callout > svg` não alcançava o `<svg>` dentro de `<q-icon>`; agora há também um tamanho padrão para qualquer ícone sem regra própria.
- **Meu espaço:** o cartão "Instalar o Quita" da referência não tinha sido portado. Ele aparece quando o navegador oferece a instalação (`beforeinstallprompt`).
- **Calendário:** "Pagos nesta semana" fica abaixo da grade no desktop, sem deixar um vazio na coluna da esquerda; no celular continua depois de "Próximos vencimentos". Os rótulos "Dias 8 a 14" não quebram mais em duas linhas.
- **Gráfico de linha no celular:** três marcas no eixo (início, meio, fim) em vez de cinco, que se sobrepunham.
- **Contas:** o selo de sessão não estica mais na largura toda no celular.
- **Confirmações:** as oito confirmações (excluir/arquivar dívida, desfazer registro, começar do zero, restaurar exemplos, apagar dados do navegador e da conta, revogar acesso e autorização) usavam a caixa nativa do navegador. Agora usam a folha do próprio app, como `U.confirm` da referência: botão de perigo nas ações destrutivas, foco inicial em Cancelar e o aviso "Guarde uma cópia antes" com download nas ações que apagam dados. Teste: `node tests/e2e/confirmacoes.mjs <perfil>` (9 verificações).
- **Datas do plano:** o mês 1 do plano é o mês atual, o mesmo da lista "O que pagar este mês". Antes, a lista dizia novembro e o gráfico de barras e os marcos chamavam o mesmo mês de dezembro, deslocando todas as previsões um mês para frente. A correção fica em `endLabel` do componente; `public/js/model.js` continua idêntico à demonstração preservada. Por isso as datas diferem das imagens de `04-telas` em um mês (ex.: set/2027 em vez de out/2027).
- **Ajustar saldo:** o detalhe da dívida ganhou o botão e o diálogo da referência (`F.adjustModal`), para quando o credor informa outro saldo. No aparelho, grava um ajuste no histórico, que não entra no total pago, e marca o saldo como confirmado hoje. Na conta, usa `POST /debts/{id}/balance-adjustments` (com `If-Match` e `Idempotency-Key`), que numa transação só atualiza o saldo, marca a confirmação de hoje e grava o ajuste na tabela `balance_adjustment` (migração V4). O ajuste aparece no histórico da conta, não entra em `/payments`, vai na exportação LGPD e é apagado com os dados da conta. Repetir a chamada com a mesma chave devolve o ajuste já feito, mesmo após a versão da dívida mudar. Desfazer na conta (`POST /balance-adjustments/{id}/reversal`, migração V5) devolve o saldo e a data de confirmação de antes e grava a reversão como um novo ajuste ligado ao original. Só vale para o ajuste mais recente ainda não desfeito da dívida e se o saldo não mudou depois dele; caso contrário responde 409 e a tela mostra o motivo. Ajustes gravados antes da V5 não guardaram a confirmação anterior: ao desfazê-los, a confirmação atual é mantida. Testes: `BalanceAdjustmentIntegrationTest` (10) e 11 verificações em `tests/e2e/oidc/login-real.mjs`. Teste: `node tests/e2e/ajuste-saldo.mjs <perfil>` (9 verificações).
- **Plano para levar:** na impressão os cartões se sobrepunham, porque o CSS de impressão trocava `minmax(0, …)` por `1fr` e as colunas cresciam além do papel. Agora o papel usa uma coluna nas grades largas, a data sai em dd/mm/aaaa, e a tabela do gráfico e "Como calculamos" abrem durante a impressão e fecham depois. Teste: `node tests/e2e/impressao.mjs <perfil>` (6 verificações).
- **Fonte:** a pilha começa por `"Inter Variable"`, nome com que a Inter 4 se registra quando instalada, para os pesos intermediários (620, 650) saírem exatos. Desde o design kit (27/11/2026), a pilha começa por `"Plus Jakarta Sans"`, com a Inter como reserva.

### Correções desta etapa

- **Bug que já existia:** o `compose.yaml` montava o volume em `/var/lib/postgresql/data`. A imagem `postgres:18` recusa esse ponto de montagem, então o banco de desenvolvimento não subia. O correto é `/var/lib/postgresql`.
- **Acessibilidade:** a barra de progresso do checklist ganhou nome acessível. O calendário usava `role="grid"` sem as linhas exigidas por esse papel, e o axe-core apontou as duas falhas.

### Cores por fase e Guardar e investir (25/11/2026)

> As cores por fase foram substituídas em 27/11/2026 pela paleta fixa do design kit. Veja a seção "Quita Mobile Design Kit" abaixo. O restante desta seção continua valendo.

- **Três cores conforme a fase.** O app muda de paleta sozinho (atributo `data-phase` no `<html>`):
  - **No aperto (terracota):** as parcelas ou o essencial passam da renda, ou menos de 25% do caminho foi pago.
  - **Saindo das dívidas (verde original):** 25% ou mais pago e o mês fecha.
  - **Venceu as dívidas (dourado):** nenhuma dívida em aberto depois de ter tido alguma.
  A tela Hoje mostra a fase atual. Em Meu espaço, "Cores da minha fase" desliga a troca e deixa o app sempre verde (chave `quita-cores-fase`). Cada fase tem versão clara e escura, e `tests/contrast.test.cjs` confere AA nas três.
- **Guardar e investir (tela Guardar).** Tem caixinhas com meta (reserva de emergência, objetivo ou investimento) e registro manual do que você guarda ou retira. Não dá para retirar mais do que está guardado, e todo movimento pode ser desfeito. A reserva sugerida é de 3 a 6 meses do essencial. O simulador de rendimento usa juros compostos com aporte mensal. O aviso muda com a fase: no aperto, lembra que juros de dívida costumam passar do rendimento; quando você vence, oferece usar o valor que ia para as parcelas como aporte. Nada movimenta dinheiro de verdade.
- **Sem login:** as caixinhas ficam na chave `quita-guardar-v1`, separada de `quita-v3`, para que `public/js/store.js` continue igual à demonstração verificada. Entram na exportação e na importação do arquivo (campo `guardar`) e são apagadas em "Apagar dados deste navegador".
- **Com login (backend):** a tela usa `/api/v1/savings`, em centavos, com o dono derivado do JWT:
  - `GET /savings` traz caixinhas, movimentos, plano e total.
  - `POST /savings/goals` cria caixinha (limite de 50) e `DELETE /savings/goals/{id}` apaga a caixinha com os movimentos.
  - `POST /savings/goals/{id}/moves` guarda (valor positivo) ou retira (negativo). Exige `Idempotency-Key`, e uma retirada maior que o guardado responde 409.
  - `DELETE /savings/moves/{id}` desfaz um movimento, mas recusa com 409 se a caixinha ficaria negativa.
  - `PUT /savings/plan` salva o plano de aporte.
  As tabelas `savings_goal`, `savings_move` e `savings_plan` vêm da migração V6. A caixinha é travada (`FOR UPDATE`) a cada movimento, então duas retiradas simultâneas não deixam o saldo negativo.
- **LGPD:** as caixinhas entram na exportação da conta (`savingsGoals`, `savingsMoves`, `savingsPlan`), são apagadas na exclusão e entram no backup, conferido pelas contagens da restauração. "Enviar dados deste aparelho para a conta" também envia as caixinhas, sem duplicar ao reenviar. Nenhuma caixinha pode terminar negativa, e se uma ficaria, nada é gravado.
- **Termos de sincronização `2026-11-25`:** como o envio passou a incluir caixinhas, quem autorizou na versão `2026-11` precisa autorizar de novo antes de importar (a API responde 403). A autorização nova revoga a antiga, e as duas ficam no histórico.
- Testes: `node tests/e2e/fases-guardar.mjs <perfil>` (15 verificações no aparelho; 13 depois do design kit, que trocou as verificações de cor por fase pela da paleta fixa); `SavingsIntegrationTest` (8, PostgreSQL real; o backend passa a 66 testes); 11 verificações novas em `tests/e2e/oidc/login-real.mjs` com login real: envio do aparelho, uso pela tela na conta e isolamento entre usuários (o total passa a 59). A auditoria axe-core agora cobre 10 telas.

### Quita Mobile Design Kit (27/11/2026)

O visual segue o pacote `Quita-Mobile-Design-Kit` (tokens, marca, ícones e as imagens de `02-telas`). O kit pede um app nativo em Flutter. Como o Flutter não está instalado nesta máquina e o projeto já é Angular com backend Java, o design foi aplicado a este frontend. Um app nativo seria uma etapa própria.

- **Tokens:** a camada "8 · Quita Mobile Design Kit" no fim de `src/styles.css` usa os valores de `04-especificacao/tokens.json`. No escuro, fundo `#03110D`, superfície `#081E17`, verde `#00C875` e lima `#B7F52C`. No claro, fundo `#F3F8F4` e texto `#10291E`. Cards têm raio 20 e botões raio 16 com 48 px de altura. Cores que mudam com o tema usam variáveis, para funcionar também no tema automático.
- **Paleta fixa:** o kit define o verde como identidade permanente. Vermelho fica para atraso e risco, dourado para conquista, azul e roxo para categorias. As cores por fase (terracota, verde e dourado) deixaram de valer e a opção "Cores da minha fase" saiu de Meu espaço. A fase continua indicada na tela Hoje, e o atributo `data-phase` continua sendo gravado no `<html>`.
- **Marca e ícones:** o símbolo "Q" com moeda e seta vem de `03-assets/brand/quita-app-icon.svg` (componente `q-mark`), com o slogan "Sua liberdade começa aqui". Os ícones do PWA, o favicon, o `theme-color` e o manifest (`#03110D`) foram trocados. Os ícones da interface (`icon.component.ts`) são os SVG do kit, com traço 1,8.
- **Navegação:** a barra inferior tem Hoje, Dívidas, Plano, Orçamento e Mais. Mais abre uma grade de duas colunas e os atalhos "Ações rápidas" e "Buscar". O topo ganhou o sino, que abre os avisos calculados no aparelho (não há notificação push), e o botão de perfil, que leva a Meu espaço.
- **Splash** (`src/index.html`): aparece só enquanto o app carrega e some quando o Angular inicia, sem espera artificial.
- **Apresentação:** em tela cheia, no primeiro acesso sem conta, em três passos (Organize, Planeje, Conquiste). "Começar agora" e "Pular" abrem a introdução em passos que já existia. "Já tenho uma conta" leva ao login.
- **Login:** abas Entrar e Criar conta, e-mail opcional e "Continuar sem conta". A senha, o cadastro e a recuperação de senha ficam na página do provedor OIDC, e o app nunca pede senha. O e-mail vira `login_hint`, e "Criar conta" envia `prompt=create`. Sem provedor configurado, a tela avisa e desativa o botão. Login com Google ou Apple só deve aparecer quando estiver configurado no provedor. Os botões "Entrar" do app abrem esta tela.
- **Telas:**
  - **Hoje:** valor disponível no orçamento, que não é saldo bancário. Progresso real, ou "—" sem pagamentos. Total inicial, pago e falta. Visão do mês com barras e o botão "Ver meu plano de quitação".
  - **Dívidas:** total em aberto e percentual pago. Filtros Todas, Em dia, Atrasadas, Quitadas e Sem confirmação. Cada card tem status e barra de progresso. Uma dívida está atrasada quando o vencimento deste mês passou sem pagamento registrado que cubra a parcela. A barra só aparece quando a base é conhecida (modo local com pagamentos), e na conta aparece só o valor pago.
  - **Detalhe da dívida:** saldo, taxa, parcela, vencimento e a lista de ações (pagar, renegociar, simular, editar, ajustar e confirmar saldo).
  - **Plano:** seletor Bola de neve/Avalanche, cartões comparáveis e "Seu plano atual" com prazo, juros, gráfico e a primeira dívida a pagar.
  - **Orçamento:** renda, uso por categoria com percentual, margem do mês e "Dica do Quita", calculada por regras e não por IA. O mês aparece só como rótulo, porque o orçamento é mensal e fixo.
  - **Guardar:** card da reserva com o botão "Registrar valor guardado" (o app não deposita), caixinhas em blocos e projeção da meta.
  - **Calendário:** navegação de mês, marcadores por dia no celular e próximos pagamentos.
  - **Simular:** "Seu novo cenário". **Negociar:** dívida escolhida e propostas informadas.
  - **Conexões:** Open Finance marcado como indisponível e cadastro manual.
  - **Meu espaço:** perfil, interruptores de tema escuro e modo discreto, e atalhos.
- **O que ficou fora:** a fonte Plus Jakarta Sans não está incluída no projeto, então o app usa Inter até os arquivos serem adicionados. As ilustrações 3D (montanha, moedas, baú, alvo) não vêm no kit como arquivos separados: no lugar delas há ícones e uma ilustração original simples na apresentação. Quita IA, Conquistas, Ajuda e notificações push não existem, e não há botões fingindo que existem.
- **Testes atualizados:** `tests/contrast.test.cjs` confere os tokens do kit (58 pares AA no claro e no escuro). `fases-guardar.mjs` confere a paleta fixa nas três fases. `introducao-paleta-a11y.mjs` passa pela apresentação e pelo login sem provedor. `impressao.mjs` pula a apresentação. `oidc/login-real.mjs` entra pela nova tela de login.
- **Backup** do código anterior ao design kit: `../backups/quita_app-antes-design-kit-20261127-1004.tgz`.

### O que não dá para provar daqui

- Uso com leitor de tela real (NVDA, VoiceOver, TalkBack) e em celulares físicos. A auditoria automática não substitui teste com pessoas.
- Fidelidade visual às imagens do design kit. As capturas estão em `../evidencias-design-kit/`, mas a aprovação lado a lado é humana.
- `prompt=create` no provedor de produção. O Keycloak de teste cobre só a entrada; o cadastro direto depende do provedor escolhido.
- Instalação do PWA pela interface do navegador. O Chrome confirma que o app é instalável (sem erros de instalabilidade), mas a instalação em si é um gesto do usuário.
- Provedor OIDC de produção. Com o Keycloak o fluxo é o mesmo; em produção é preciso configurar `OIDC_ISSUER_URI` e `public/oidc-config.json` com o provedor escolhido.
- Open Finance, IA e notificações: continuam fora, por dependerem de provedor, contrato e consentimento. A tela Conexões mostra isso.

A tela Negociar compara uma proposta à vista ou parcelada com o plano atual, incluindo taxa implícita aproximada e impacto local no custo e prazo total. A estimativa é feita no navegador com o motor de referência; o backend também expõe `POST /offers/compare` com o mesmo cálculo em centavos. A proposta não é enviada nem aceita pelo aplicativo.

A tela Calendário usa os dias de vencimento e de recebimento informados para mostrar eventos mensais, peso das parcelas por semana, próximos vencimentos e registros manuais feitos na semana. Ela exporta os próximos lembretes em arquivo `.ics`, com valores opcionais. Vencimentos não informados ficam de fora; o calendário não verifica saldo bancário nem confirma pagamentos.

A tela Contas e conexões mostra o estado observável da sessão OIDC e da API e separa os recursos disponíveis das integrações que ainda não existem. O card de Open Finance aparece como indisponível. Não há Open Finance, conexão bancária ou notificações automáticas; a interface não apresenta controles que sugiram essas integrações.
