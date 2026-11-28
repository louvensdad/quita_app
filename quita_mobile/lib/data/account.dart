import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Provedor de login e API. Vem de --dart-define no build; sem isso o login fica indisponível (e o app explica).
/// Ex.: flutter run --dart-define=QUITA_OIDC_ISSUER=http://127.0.0.1:8180/realms/quita
///      --dart-define=QUITA_OIDC_CLIENT_ID=quita-mobile --dart-define=QUITA_API_URL=http://127.0.0.1:8080
class AuthConfig {
  const AuthConfig({required this.issuer, required this.clientId, required this.apiUrl, this.redirectUrl = 'br.com.quita.quita:/oauthredirect'});
  final String issuer, clientId, apiUrl, redirectUrl;

  /// http só é aceito para endereços locais de desenvolvimento.
  bool get insecureDev => issuer.startsWith('http://') && _local(issuer) || apiUrl.startsWith('http://') && _local(apiUrl);
  static bool _local(String u) => RegExp(r'^http://(127\.0\.0\.1|localhost|10\.0\.2\.2)(:\d+)?(/|$)').hasMatch(u);

  /// Configuração válida: https em produção; http apenas local.
  bool get valid => [issuer, apiUrl].every((u) => u.startsWith('https://') || _local(u)) && clientId.isNotEmpty;

  static AuthConfig? fromEnvironment() {
    const issuer = String.fromEnvironment('QUITA_OIDC_ISSUER'), client = String.fromEnvironment('QUITA_OIDC_CLIENT_ID'), api = String.fromEnvironment('QUITA_API_URL');
    if (issuer.isEmpty || client.isEmpty || api.isEmpty) return null;
    final c = AuthConfig(issuer: issuer, clientId: client, apiUrl: api.endsWith('/') ? api.substring(0, api.length - 1) : api);
    return c.valid ? c : null;
  }
}

class AuthSession {
  AuthSession({required this.accessToken, this.refreshToken, this.idToken, required this.expiresAt, this.name, this.email});
  final String accessToken;
  final String? refreshToken, idToken, name, email;
  final DateTime expiresAt;
  bool expiringSoon(DateTime now) => now.isAfter(expiresAt.subtract(const Duration(seconds: 30)));
  Map<String, dynamic> toJson() => {'accessToken': accessToken, 'refreshToken': refreshToken, 'idToken': idToken, 'expiresAt': expiresAt.toIso8601String(), 'name': name, 'email': email};
  static AuthSession fromJson(Map<String, dynamic> j) => AuthSession(
      accessToken: j['accessToken'] as String, refreshToken: j['refreshToken'] as String?, idToken: j['idToken'] as String?, expiresAt: DateTime.parse(j['expiresAt'] as String),
      name: j['name'] as String?, email: j['email'] as String?);

  /// Nome e e-mail vêm do id_token (sem validar assinatura: só para mostrar na tela; a API valida o access token).
  static ({String? name, String? email}) claims(String? idToken) {
    try {
      final part = idToken!.split('.')[1];
      final j = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(part)))) as Map<String, dynamic>;
      return (name: (j['name'] ?? j['preferred_username']) as String?, email: j['email'] as String?);
    } catch (_) {
      return (name: null, email: null);
    }
  }
}

class AuthCancelled implements Exception {}

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status; // 0 = sem conexão
  final String message;
  @override
  String toString() => message;
}

/// Login no navegador do sistema (Authorization Code com PKCE). A senha nunca passa pelo app.
abstract class AuthGateway {
  Future<AuthSession> signIn(AuthConfig c, {bool signup = false, String? loginHint});
  Future<AuthSession> refresh(AuthConfig c, AuthSession s);
  Future<void> signOut(AuthConfig c, AuthSession s);
}

class AppAuthGateway implements AuthGateway {
  AppAuthGateway({http.Client? client}) : _http = client ?? http.Client();
  final _appAuth = const FlutterAppAuth();
  final http.Client _http;
  static const _scopes = ['openid', 'profile', 'email', 'offline_access'];

  AuthSession _session(String? access, String? refresh, String? id, DateTime? exp, [AuthSession? old]) {
    final c = AuthSession.claims(id ?? old?.idToken);
    return AuthSession(accessToken: access!, refreshToken: refresh ?? old?.refreshToken, idToken: id ?? old?.idToken, expiresAt: exp ?? DateTime.now().add(const Duration(minutes: 5)), name: c.name ?? old?.name, email: c.email ?? old?.email);
  }

  @override
  Future<AuthSession> signIn(AuthConfig c, {bool signup = false, String? loginHint}) async {
    try {
      final r = await _appAuth.authorizeAndExchangeCode(AuthorizationTokenRequest(c.clientId, c.redirectUrl,
          issuer: c.issuer, scopes: _scopes, loginHint: loginHint, promptValues: signup ? const ['create'] : null, allowInsecureConnections: c.insecureDev));
      return _session(r.accessToken, r.refreshToken, r.idToken, r.accessTokenExpirationDateTime);
    } on FlutterAppAuthUserCancelledException {
      throw AuthCancelled();
    } on PlatformException catch (e) {
      throw ApiException(0, 'Não foi possível entrar: ${e.message ?? e.code}');
    }
  }

  @override
  Future<AuthSession> refresh(AuthConfig c, AuthSession s) async {
    final r = await _appAuth.token(TokenRequest(c.clientId, c.redirectUrl, issuer: c.issuer, refreshToken: s.refreshToken, scopes: _scopes, allowInsecureConnections: c.insecureDev));
    return _session(r.accessToken, r.refreshToken, r.idToken, r.accessTokenExpirationDateTime, s);
  }

  @override
  Future<void> signOut(AuthConfig c, AuthSession s) async {
    // O logout do provedor não derruba a sessão offline: o token de renovação continuaria valendo no servidor.
    final rt = s.refreshToken;
    if (rt != null) await revokeRefreshToken(_http, c, rt);
    try {
      await _appAuth.endSession(EndSessionRequest(idTokenHint: s.idToken, postLogoutRedirectUrl: c.redirectUrl, issuer: c.issuer, allowInsecureConnections: c.insecureDev));
    } catch (_) {
      // Sair do provedor é melhor esforço: a sessão local é apagada de qualquer forma.
    }
  }
}

/// Revoga o token de renovação no provedor (RFC 7009), achando o endpoint na descoberta do OIDC.
/// Melhor esforço: devolve false se o provedor não tiver o endpoint ou não responder.
Future<bool> revokeRefreshToken(http.Client client, AuthConfig c, String refreshToken) async {
  try {
    final base = c.issuer.endsWith('/') ? c.issuer.substring(0, c.issuer.length - 1) : c.issuer;
    final d = await client.get(Uri.parse('$base/.well-known/openid-configuration')).timeout(const Duration(seconds: 10));
    if (d.statusCode != 200) return false;
    final endpoint = (jsonDecode(utf8.decode(d.bodyBytes)) as Map<String, dynamic>)['revocation_endpoint'] as String?;
    if (endpoint == null) return false;
    final r = await client.post(Uri.parse(endpoint), body: {'token': refreshToken, 'token_type_hint': 'refresh_token', 'client_id': c.clientId}).timeout(const Duration(seconds: 10));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// Onde a sessão fica guardada. No aparelho, armazenamento seguro (Keystore/Keychain); nos testes, memória.
abstract class SessionStore {
  Future<String?> read();
  Future<void> write(String v);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  static const _key = 'quita-session';
  final _s = const FlutterSecureStorage();
  @override
  Future<String?> read() => _s.read(key: _key);
  @override
  Future<void> write(String v) => _s.write(key: _key, value: v);
  @override
  Future<void> clear() => _s.delete(key: _key);
}

class MemorySessionStore implements SessionStore {
  String? v;
  @override
  Future<String?> read() async => v;
  @override
  Future<void> write(String x) async => v = x;
  @override
  Future<void> clear() async => v = null;
}

/// Versão dos termos de sincronização aceita pelo backend (ConsentController.CURRENT_TERMS).
const dataSyncTerms = '2026-11-25';

class Consent {
  Consent(this.id, this.termsVersion, this.revokedAt);
  final String id, termsVersion;
  final String? revokedAt;
  bool get current => revokedAt == null && termsVersion == dataSyncTerms;
}

class ImportReport {
  ImportReport(this.j);
  final Map<String, dynamic> j;
  int n(String k) => (j[k] as num?)?.toInt() ?? 0;
  String get budget => '${j['budget'] ?? ''}';
}

/// Conta do Quita: sessão, perfil, consentimento e sincronização com a API.
class AccountService extends ChangeNotifier {
  AccountService({this.config, AuthGateway? gateway, SessionStore? store, http.Client? client, DateTime Function()? clock})
      : gateway = gateway ?? AppAuthGateway(),
        store = store ?? SecureSessionStore(),
        client = client ?? http.Client(),
        clock = clock ?? DateTime.now;

  final AuthConfig? config;
  final AuthGateway gateway;
  final SessionStore store;
  final http.Client client;
  final DateTime Function() clock;
  AuthSession? session;
  bool busy = false;

  bool get available => config != null;
  bool get signedIn => session != null;
  String get displayName => session?.name ?? session?.email ?? 'Sua conta';

  Future<void> load() async {
    try {
      final raw = await store.read();
      if (raw != null) session = AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await store.clear();
    }
    notifyListeners();
  }

  Future<T> _busy<T>(Future<T> Function() f) async {
    busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Abre o navegador do sistema. Lança [AuthCancelled] se a pessoa fechar.
  Future<void> signIn({bool signup = false, String? loginHint}) => _busy(() async {
        final s = await gateway.signIn(config!, signup: signup, loginHint: loginHint);
        session = s;
        await store.write(jsonEncode(s.toJson()));
      });

  /// Sai da conta neste aparelho. Com [remote], também encerra a sessão no provedor (abre o navegador).
  Future<void> signOut({bool remote = true}) async {
    final s = session;
    session = null;
    await store.clear();
    notifyListeners();
    if (remote && s != null && config != null) await gateway.signOut(config!, s);
  }

  Future<String> _token() async {
    var s = session;
    if (s == null) throw ApiException(401, 'Entre na sua conta para continuar.');
    if (s.expiringSoon(clock()) && s.refreshToken != null) {
      try {
        s = await gateway.refresh(config!, s);
        session = s;
        await store.write(jsonEncode(s.toJson()));
      } catch (_) {
        await signOut(remote: false);
        throw ApiException(401, 'Sua sessão expirou. Entre novamente.');
      }
    }
    return s.accessToken;
  }

  Future<dynamic> _send(String method, String path, {Object? body}) async {
    final uri = Uri.parse('${config!.apiUrl}$path');
    http.Response r;
    try {
      final req = http.Request(method, uri)
        ..headers['Authorization'] = 'Bearer ${await _token()}'
        ..headers['Accept'] = 'application/json';
      if (body != null) {
        req.headers['Content-Type'] = 'application/json';
        req.body = jsonEncode(body);
      }
      r = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 30)));
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(0, 'Sem conexão com o servidor do Quita. Seus dados continuam neste aparelho.');
    }
    if (r.statusCode == 401) {
      await signOut(remote: false);
      throw ApiException(401, 'Sua sessão expirou. Entre novamente.');
    }
    if (r.statusCode >= 400) {
      String msg = 'O servidor recusou o pedido (${r.statusCode}).';
      try {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        if (j is Map && j['message'] is String && (j['message'] as String).isNotEmpty) msg = j['message'] as String;
        if (j is Map && j['detail'] is String && (j['detail'] as String).isNotEmpty) msg = j['detail'] as String;
      } catch (_) {}
      throw ApiException(r.statusCode, msg);
    }
    return r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<String?> profileName() async => ((await _send('GET', '/api/v1/me')) as Map)['name'] as String?;

  Future<Consent?> syncConsent() async {
    final list = (await _send('GET', '/api/v1/consents')) as List;
    for (final c in list.cast<Map>()) {
      if (c['purpose'] == 'DATA_SYNC' && c['revokedAt'] == null) return Consent('${c['id']}', '${c['termsVersion']}', null);
    }
    return null;
  }

  Future<void> grantSync() => _send('POST', '/api/v1/consents', body: {'purpose': 'DATA_SYNC', 'termsVersion': dataSyncTerms});
  Future<void> revoke(Consent c) => _send('DELETE', '/api/v1/consents/${Uri.encodeComponent(c.id)}');

  Future<ImportReport> previewUpload(Map<String, dynamic> payload) => _busy(() async => ImportReport(((await _send('POST', '/api/v1/data/import/preview', body: payload)) as Map).cast<String, dynamic>()));
  Future<ImportReport> upload(Map<String, dynamic> payload) => _busy(() async => ImportReport(((await _send('POST', '/api/v1/data/import', body: payload)) as Map).cast<String, dynamic>()));
  Future<Map<String, dynamic>> download() => _busy(() async => ((await _send('GET', '/api/v1/data/export')) as Map).cast<String, dynamic>());
}
