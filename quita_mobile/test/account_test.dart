import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quita/app/app.dart';
import 'package:quita/data/account.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/data/sync_mapping.dart';
import 'package:quita/domain/model.dart';
import 'package:quita/domain/savings.dart';

final now = DateTime(2026, 11, 27, 10);
const cfg = AuthConfig(issuer: 'http://127.0.0.1:8180/realms/quita', clientId: 'quita-mobile', apiUrl: 'http://127.0.0.1:8080');

String idToken(Map<String, dynamic> claims) => 'x.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.y';

class FakeGateway implements AuthGateway {
  int signIns = 0, refreshes = 0, signOuts = 0;
  bool cancel = false;
  DateTime expires = DateTime(2026, 11, 27, 11);
  @override
  Future<AuthSession> signIn(AuthConfig c, {bool signup = false, String? loginHint}) async {
    if (cancel) throw AuthCancelled();
    signIns++;
    return AuthSession(accessToken: 'tok1', refreshToken: 'r1', idToken: idToken({'name': 'Ana Teste', 'email': 'ana@example.test'}), expiresAt: expires, name: 'Ana Teste', email: 'ana@example.test');
  }

  @override
  Future<AuthSession> refresh(AuthConfig c, AuthSession s) async {
    refreshes++;
    return AuthSession(accessToken: 'tok2', refreshToken: 'r2', idToken: s.idToken, expiresAt: DateTime(2026, 11, 27, 12), name: s.name, email: s.email);
  }

  @override
  Future<void> signOut(AuthConfig c, AuthSession s) async => signOuts++;
}

/// Servidor mínimo: guarda o que foi importado por importKey (como o DataController) e devolve a exportação.
class FakeServer {
  final requests = <http.Request>[];
  bool consent = false;
  final debts = <String, Map<String, dynamic>>{}, payments = <String, Map<String, dynamic>>{};
  int status = 200;
  Map<String, dynamic>? exportBody;

  MockClient get client => MockClient((r) async {
        requests.add(r);
        if (status != 200) return http.Response(jsonEncode({'detail': 'Falha simulada'}), status);
        if (r.headers['Authorization'] == null) return http.Response('', 401);
        final path = r.url.path;
        if (path == '/api/v1/consents' && r.method == 'GET') {
          return http.Response(jsonEncode(consent ? [{'id': 'c1', 'purpose': 'DATA_SYNC', 'termsVersion': dataSyncTerms, 'revokedAt': null}] : []), 200);
        }
        if (path == '/api/v1/consents' && r.method == 'POST') {
          consent = true;
          return http.Response('{}', 201);
        }
        if (path.startsWith('/api/v1/data/import')) {
          final apply = path.endsWith('/import');
          if (apply && !consent) return http.Response(jsonEncode({'detail': 'Autorize a sincronização dos dados antes de importar.'}), 403);
          final b = jsonDecode(r.body) as Map<String, dynamic>;
          var dc = 0, de = 0, pc = 0, pe = 0;
          for (final d in (b['debts'] as List).cast<Map<String, dynamic>>()) {
            if (debts.containsKey(d['importKey'])) {
              de++;
            } else {
              dc++;
              if (apply) debts[d['importKey'] as String] = d;
            }
          }
          for (final p in (b['payments'] as List).cast<Map<String, dynamic>>()) {
            if (payments.containsKey(p['importKey'])) {
              pe++;
            } else {
              pc++;
              if (apply) payments[p['importKey'] as String] = p;
            }
          }
          return http.Response(jsonEncode({'debtsCreated': dc, 'debtsExisting': de, 'paymentsCreated': pc, 'paymentsExisting': pe, 'budget': 'criado', 'goalsCreated': 0, 'movesCreated': 0}), 200);
        }
        // Como o backend: JSON em UTF-8 (sem charset, http.Response usaria Latin-1 e quebraria os acentos).
        if (path == '/api/v1/data/export') {
          return http.Response.bytes(utf8.encode(jsonEncode(exportBody ?? {'format': 'quita-conta-v1', 'debts': [], 'payments': []})), 200, headers: {'content-type': 'application/json'});
        }
        if (path == '/api/v1/me') return http.Response(jsonEncode({'name': 'Ana'}), 200);
        return http.Response('', 404);
      });
}

Map<String, dynamic> sampleExport() => {
      'format': 'quita-conta-v1',
      'profile': {'display_name': 'Ana'},
      'budget': {'income_cents': 500000, 'essentials_cents': 250000, 'reserve_cents': 30000, 'pay_day': 5},
      'debts': [
        {'id': 'u1', 'import_key': 'u1', 'name': 'Cartão', 'balance_cents': 300000, 'monthly_rate': 9.9, 'minimum_cents': 25000, 'due_day': 15, 'essential_risk': false, 'status': 'ACTIVE', 'confirmed_at': '2026-11-01', 'created_at': '2026-10-01T10:00:00Z'},
        {'id': 'u2', 'import_key': 'mobile:abc:debt:7', 'name': 'Luz', 'balance_cents': 40000, 'monthly_rate': null, 'minimum_cents': 10000, 'due_day': 31, 'essential_risk': true, 'status': 'ACTIVE', 'confirmed_at': null, 'created_at': '2026-10-02T10:00:00Z'},
        {'id': 'u3', 'import_key': 'u3', 'name': 'Apagada', 'balance_cents': 1, 'minimum_cents': 1, 'status': 'DELETED'},
      ],
      'payments': [
        {'id': 'p1', 'debt_id': 'u1', 'amount_cents': 25000, 'paid_on': '2026-11-10', 'source': 'MANUAL', 'status': 'RECORDED', 'idempotency_key': 'k1', 'created_at': '2026-11-10T12:00:00Z'},
        {'id': 'p2', 'debt_id': 'u1', 'amount_cents': 5000, 'paid_on': '2026-11-11', 'source': 'MANUAL', 'status': 'REVERSED', 'idempotency_key': 'k2', 'created_at': '2026-11-11T12:00:00Z'},
        {'id': 'p3', 'debt_id': 'u1', 'amount_cents': 5000, 'paid_on': '2026-11-12', 'source': 'REVERSAL', 'status': 'REVERSED', 'idempotency_key': 'reversal:p2', 'created_at': '2026-11-12T12:00:00Z'},
      ],
      'balanceAdjustments': [
        {'id': 'a1', 'debt_id': 'u2', 'previous_cents': 45000, 'new_cents': 40000, 'adjusted_on': '2026-11-05', 'source': 'MANUAL', 'status': 'RECORDED', 'created_at': '2026-11-05T12:00:00Z'},
      ],
      'plans': [
        {'version': 1, 'strategy': 'snow', 'budget_cents': 100000},
        {'version': 2, 'strategy': 'avalanche', 'budget_cents': 150000},
      ],
      'scenarios': [
        {'name': 'Bico', 'parameters': jsonEncode({'name': 'Bico', 'method': 'snow', 'budgetCents': 160000, 'extraCents': 0, 'adjustments': [{'from': 1, 'to': 3, 'amountCents': 20000}]}), 'created_at': '2026-11-20T10:00:00Z'},
      ],
      'savingsGoals': [
        {'id': 'g1', 'import_key': 'g1', 'name': 'Reserva', 'kind': 'reserva', 'target_cents': 750000, 'created_at': '2026-10-01T00:00:00Z'},
      ],
      'savingsMoves': [
        {'id': 'm1', 'goal_id': 'g1', 'amount_cents': 100000, 'moved_on': '2026-11-02', 'idempotency_key': 'mk1', 'created_at': '2026-11-02T00:00:00Z'},
        {'id': 'm2', 'goal_id': 'g1', 'amount_cents': -20000, 'moved_on': '2026-11-03', 'idempotency_key': null, 'created_at': '2026-11-03T00:00:00Z'},
      ],
      'savingsPlan': {'monthly_cents': 30000, 'monthly_rate': 0.9, 'months': 12},
    };

AccountService account(FakeServer s, FakeGateway g, {MemorySessionStore? store}) =>
    AccountService(config: cfg, gateway: g, store: store ?? MemorySessionStore(), client: s.client, clock: () => now);

void main() {
  group('configuração', () {
    test('http só para endereços locais; https sempre', () {
      expect(cfg.valid, isTrue);
      expect(cfg.insecureDev, isTrue);
      expect(const AuthConfig(issuer: 'http://exemplo.com/realms/q', clientId: 'a', apiUrl: 'https://api').valid, isFalse);
      expect(const AuthConfig(issuer: 'https://id.quita.app/realms/q', clientId: 'a', apiUrl: 'https://api.quita.app').insecureDev, isFalse);
      expect(AuthConfig.fromEnvironment(), isNull, reason: 'sem --dart-define o login fica indisponível');
    });

    test('nome e e-mail vêm do id_token', () {
      final c = AuthSession.claims(idToken({'preferred_username': 'ana', 'email': 'ana@example.test'}));
      expect((c.name, c.email), ('ana', 'ana@example.test'));
      expect(AuthSession.claims('lixo').name, isNull);
    });
  });

  group('sessão e API', () {
    test('entra, guarda no armazenamento seguro e envia o Bearer', () async {
      final s = FakeServer(), g = FakeGateway(), store = MemorySessionStore();
      final a = account(s, g, store: store);
      await a.signIn();
      expect(a.signedIn, isTrue);
      expect(a.displayName, 'Ana Teste');
      expect(store.v, contains('tok1'));
      expect(await a.profileName(), 'Ana');
      expect(s.requests.last.headers['Authorization'], 'Bearer tok1');
      final again = account(s, g, store: store);
      await again.load();
      expect(again.signedIn, isTrue);
    });

    test('token perto de expirar é renovado antes da chamada', () async {
      final s = FakeServer(), g = FakeGateway()..expires = DateTime(2026, 11, 27, 10, 0, 20);
      final a = account(s, g);
      await a.signIn();
      await a.profileName();
      expect(g.refreshes, 1);
      expect(s.requests.last.headers['Authorization'], 'Bearer tok2');
    });

    test('401 encerra a sessão local sem abrir o navegador', () async {
      final s = FakeServer()..status = 401, g = FakeGateway();
      final a = account(s, g);
      await a.signIn();
      await expectLater(a.profileName(), throwsA(isA<ApiException>().having((e) => e.message, 'msg', contains('expirou'))));
      expect(a.signedIn, isFalse);
      expect(g.signOuts, 0);
    });

    test('erro do servidor chega com a mensagem dele; sem rede vira mensagem clara', () async {
      final s = FakeServer()..status = 409, g = FakeGateway();
      final a = account(s, g);
      await a.signIn();
      await expectLater(a.profileName(), throwsA(isA<ApiException>().having((e) => e.message, 'msg', 'Falha simulada')));
      final off = AccountService(config: cfg, gateway: g, store: MemorySessionStore(), client: MockClient((_) async => throw Exception('rede')), clock: () => now);
      await off.signIn();
      await expectLater(off.profileName(), throwsA(isA<ApiException>().having((e) => e.status, 'status', 0)));
    });

    test('cancelar o login não muda nada', () async {
      final a = account(FakeServer(), FakeGateway()..cancel = true);
      await expectLater(a.signIn(), throwsA(isA<AuthCancelled>()));
      expect(a.signedIn, isFalse);
    });
  });

  group('enviar para a conta', () {
    test('chaves estáveis: enviar duas vezes não duplica; desfeitos e datas futuras não vão', () async {
      final st = AppState(store: MemoryStore(), clock: () => now);
      await st.load();
      await st.startDemo();
      final d = st.debts.first;
      await st.registerPayment(d, 10000, '2026-11-20');
      await st.registerPayment(d, 5000, '2026-11-21');
      await st.undo(st.history.last);
      await st.registerPayment(d, 1000, '2026-12-01'); // futura
      final p = buildImportPayload(st);
      expect((p['debts'] as List).length, 4);
      expect((p['payments'] as List).single['amountCents'], 10000);
      expect((p['debts'] as List).first['importKey'], 'mobile:${st.installId}:debt:${d.id}');
      expect(st.installId, hasLength(12));
      expect((p['savingsGoals'] as List).map((g) => g['kind']), ['reserva', 'objetivo', 'objetivo']);
      final goalSum = (p['savingsMoves'] as List).fold<int>(0, (a, m) => a + (m['amountCents'] as int));
      expect(goalSum, st.savedTotal);

      final s = FakeServer(), a = account(s, FakeGateway());
      await a.signIn();
      await expectLater(a.upload(p), throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)));
      await a.grantSync();
      final r1 = await a.upload(p);
      expect((r1.n('debtsCreated'), r1.n('paymentsCreated')), (4, 1));
      final r2 = await a.previewUpload(buildImportPayload(st));
      expect((r2.n('debtsCreated'), r2.n('debtsExisting'), r2.n('paymentsCreated')), (0, 4, 0));
    });
  });

  group('trazer da conta', () {
    test('exportação vira cópia local fiel', () async {
      final st = AppState(store: MemoryStore(), clock: () => now);
      await st.load();
      await st.addGoal(name: 'Antiga', kind: GoalKind.reserve, target: 0, icon: 'moradia');
      st.goals.first.remoteKey = 'g1';
      final p = st.previewImport(exportToLocalJson(sampleExport(), st))!;
      final o = p.state;
      expect(o.name, 'Ana');
      expect(o.debts.map((d) => d.name), ['Cartão', 'Luz']);
      expect(o.debts.last.remoteKey, 'mobile:abc:debt:7');
      expect(o.debts.first.rate, 9.9);
      expect(o.debts.last.rate, isNull);
      expect(o.debts.first.balance, 300000, reason: 'saldo cadastrado da conta; pagamentos não são descontados de novo');
      final pays = o.history.where((h) => h.kind == MoveKind.payment).toList();
      expect(pays.map((h) => (h.amount, h.reversed)), [(25000, false), (5000, true)]);
      expect(o.history.where((h) => h.kind == MoveKind.adjustment).single.amount, -5000);
      expect((o.budget.income, o.budget.plan, o.budget.incomeDay), (500000, 150000, 5));
      expect(o.method.name, 'avalanche');
      expect(o.goals.single.icon, 'moradia', reason: 'ícone da caixinha fica o deste aparelho');
      expect(o.saved(o.goals.single.id), 80000);
      expect(o.scenarios.single.events.single.len, 3);
      expect(o.savingsPlan.monthly, 30000);
      // Ao enviar depois de trazer, as chaves são as da conta: nada duplica.
      await st.applyImport(p);
      final again = buildImportPayload(st);
      expect((again['debts'] as List).map((d) => d['importKey']), ['u1', 'mobile:abc:debt:7']);
      expect((again['payments'] as List).single['importKey'], 'k1');
    });

    test('formato desconhecido é recusado', () {
      final st = AppState(store: MemoryStore(), clock: () => now);
      expect(() => exportToLocalJson({'format': 'outro'}, st), throwsFormatException);
    });
  });

  testWidgets('primeiro acesso com conta que já tem dados abre direto nas abas', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = FakeServer()..exportBody = sampleExport();
    final st = AppState(store: MemoryStore(), clock: () => now, account: account(s, FakeGateway()));
    await t.pumpWidget(QuitaApp(state: st));
    await st.load();
    await t.pumpAndSettle();
    await t.tap(find.text('Já tenho uma conta'));
    await t.pumpAndSettle();
    expect(find.text('Login ainda não configurado no app'), findsNothing);
    await t.tap(find.text('Continuar para entrar'));
    await t.pumpAndSettle();
    expect(st.onboarded, isTrue);
    expect(st.debts.length, 2);
    expect(find.text('Hoje'), findsWidgets);
  });

  testWidgets('primeiro acesso com conta vazia leva à escolha de como começar', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final st = AppState(store: MemoryStore(), clock: () => now, account: account(FakeServer(), FakeGateway()));
    await t.pumpWidget(QuitaApp(state: st));
    await st.load();
    await t.pumpAndSettle();
    await t.tap(find.text('Já tenho uma conta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Criar conta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continuar para criar conta'));
    await t.pumpAndSettle();
    expect(st.onboarded, isFalse);
    expect(st.account.signedIn, isTrue);
    expect(find.text('Como você quer começar?'), findsOneWidget);
  });

  testWidgets('entrar pela tela Conexões mantém a tela aberta e mostra a conta', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final st = AppState(store: MemoryStore(), clock: () => now, account: account(FakeServer(), FakeGateway()));
    await t.pumpWidget(QuitaApp(state: st));
    await st.load();
    await st.startDemo();
    await t.pumpAndSettle();
    await t.tap(find.text('Mais').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Conexões'));
    await t.pumpAndSettle();
    await t.tap(find.text('Entrar na conta'));
    await t.pumpAndSettle();
    expect(st.account.signedIn, isTrue);
    expect(find.text('Contas e conexões'), findsOneWidget);
    expect(find.text('Enviar dados deste aparelho'), findsOneWidget);
  });

  group('revogação do token ao sair', () {
    const c = AuthConfig(issuer: 'http://127.0.0.1:8180/realms/quita', clientId: 'quita-mobile', apiUrl: 'http://127.0.0.1:8080');

    test('acha o endpoint na descoberta e revoga o token de renovação', () async {
      Map<String, String>? sent;
      final client = MockClient((r) async {
        if (r.url.path.endsWith('/.well-known/openid-configuration')) {
          return http.Response(jsonEncode({'revocation_endpoint': 'http://127.0.0.1:8180/realms/quita/protocol/openid-connect/revoke'}), 200);
        }
        if (r.method == 'POST' && r.url.path.endsWith('/revoke')) {
          sent = r.bodyFields;
          return http.Response('', 200);
        }
        return http.Response('', 404);
      });
      expect(await revokeRefreshToken(client, c, 'rt-1'), isTrue);
      expect(sent, {'token': 'rt-1', 'token_type_hint': 'refresh_token', 'client_id': 'quita-mobile'});
    });

    test('provedor sem endpoint de revogação ou fora do ar não quebra a saída', () async {
      expect(await revokeRefreshToken(MockClient((_) async => http.Response(jsonEncode({}), 200)), c, 'rt'), isFalse);
      expect(await revokeRefreshToken(MockClient((_) async => throw http.ClientException('sem rede')), c, 'rt'), isFalse);
    });
  });
}
