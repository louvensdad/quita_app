import { HttpClient } from '@angular/common/http';
import { Injectable, signal } from '@angular/core';
import { User, UserManager, WebStorageStateStore } from 'oidc-client-ts';
import { firstValueFrom } from 'rxjs';

interface OidcRuntimeConfig {
  issuer: string;
  clientId: string;
  redirectUri?: string;
  postLogoutRedirectUri?: string;
  scope?: string;
}

@Injectable({ providedIn: 'root' })
export class OidcAuthService {
  private manager: UserManager | null = null;
  readonly configured = signal(false);
  readonly authenticated = signal(false);
  readonly displayName = signal('');
  private readonly accessToken = signal<string | null>(null);
  private readonly expiresAt = signal<number | null>(null);

  constructor(private readonly http: HttpClient) {}

  async initialize(): Promise<void> {
    let config: OidcRuntimeConfig;
    try {
      config = await firstValueFrom(this.http.get<OidcRuntimeConfig>('/oidc-config.json'));
    } catch {
      return;
    }
    const issuer = config.issuer?.trim();
    const clientId = config.clientId?.trim();
    if (!issuer || !clientId) return;

    const redirectUri = config.redirectUri?.trim() || `${window.location.origin}/`;
    const postLogoutRedirectUri = config.postLogoutRedirectUri?.trim() || `${window.location.origin}/`;
    this.manager = new UserManager({
      authority: issuer,
      client_id: clientId,
      redirect_uri: redirectUri,
      post_logout_redirect_uri: postLogoutRedirectUri,
      response_type: 'code',
      scope: config.scope?.trim() || 'openid profile email',
      automaticSilentRenew: false,
      loadUserInfo: false,
      userStore: new WebStorageStateStore({ store: window.sessionStorage }),
      stateStore: new WebStorageStateStore({ store: window.sessionStorage })
    });
    this.configured.set(true);

    try {
      const query = new URLSearchParams(window.location.search);
      if (query.has('code') || query.has('error')) {
        await this.manager.signinRedirectCallback();
        window.history.replaceState({}, document.title, window.location.pathname + window.location.hash);
      } else if (query.has('state')) {
        await this.manager.signoutRedirectCallback();
        window.history.replaceState({}, document.title, window.location.pathname + window.location.hash);
      }
      const user = await this.manager.getUser();
      this.applyUser(user);
      this.manager.events.addUserLoaded(user => this.applyUser(user));
      this.manager.events.addUserUnloaded(() => this.applyUser(null));
    } catch (error) {
      this.applyUser(null);
      console.error('Falha ao concluir a sessão OIDC.', error);
    }
  }

  token(): string | null {
    const token = this.accessToken();
    const expiry = this.expiresAt();
    if (!token || (expiry !== null && Date.now() >= expiry * 1000)) {
      this.authenticated.set(false);
      return null;
    }
    return token;
  }

  /**
   * Abre a página de login do provedor (Authorization Code + PKCE). A senha nunca é digitada no app.
   * `email` vira login_hint; `signup` pede a tela de cadastro (prompt=create, OpenID Connect Prompt Create).
   */
  async login(opts: { email?: string; signup?: boolean } = {}): Promise<void> {
    if (!this.manager) return;
    const email = opts.email?.trim();
    await this.manager.signinRedirect({
      ...(email ? { login_hint: email } : {}),
      ...(opts.signup ? { prompt: 'create' } : {})
    });
  }

  async logout(): Promise<void> {
    if (!this.manager) return;
    await this.manager.signoutRedirect();
  }

  private applyUser(user: User | null): void {
    const valid = !!user && !user.expired && !!user.access_token;
    this.accessToken.set(valid ? user!.access_token : null);
    this.expiresAt.set(valid ? user!.expires_at ?? null : null);
    this.authenticated.set(valid);
    this.displayName.set(valid ? String(user!.profile.name || user!.profile.preferred_username || '') : '');
  }
}
