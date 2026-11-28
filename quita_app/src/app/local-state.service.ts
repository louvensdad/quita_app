import { Injectable, signal } from '@angular/core';

/** Estado local no formato v3 do app de referência (store.js). Valores em reais, como no app-v3. */
export interface LocalDebt { id: number; name: string; balance: number; rate: number | null; minimum: number; day: number; essential: boolean; confirmedAt: string | null; }
export interface LocalState {
  version: 3; name: string; demo: boolean; onboarded: boolean; theme: 'auto' | 'light' | 'dark'; privacy: boolean;
  income: number; incomeDay: number | null; expenses: number; reserve: number; budget: number;
  method: 'snow' | 'avalanche'; unknownRate: number; debts: LocalDebt[]; paid: number;
  history: Array<{ paymentId: number; debtId: number | null; name: string; amount: number; date: string; iso: string | null; kind: 'payment' | 'adjustment' }>;
  scenarios: unknown[];
}
interface QuitaStoreApi {
  KEY: string;
  defaults(): LocalState;
  blank(keep?: Partial<LocalState>): LocalState;
  normalize(raw: unknown): { ok: true; state: LocalState } | { ok: false; error: string };
  load(storage?: Storage): { state: LocalState; migrated: boolean; from?: string };
  save(state: LocalState, storage?: Storage): boolean;
  eraseAll(storage?: Storage): boolean;
  toJSON(state: LocalState): string;
}
declare global { interface Window { QuitaStore?: QuitaStoreApi; } }

/**
 * Persistência local na chave quita-v3, com migração de quita-v2 e quita-v1 sem apagar as chaves antigas.
 * Usa o store.js verificado do app de referência; nada aqui é enviado à API.
 */
@Injectable({ providedIn: 'root' })
export class LocalStateService {
  readonly migratedFrom = signal<string | null>(null);
  readonly storageAvailable = signal(true);

  private get store(): QuitaStoreApi {
    if (!window.QuitaStore) throw new Error('store.js não carregado');
    return window.QuitaStore;
  }

  load(): LocalState {
    try {
      const result = this.store.load(window.localStorage);
      if (result.migrated && result.from) this.migratedFrom.set(result.from);
      return result.state;
    } catch {
      this.storageAvailable.set(false);
      return this.store.defaults();
    }
  }

  save(state: LocalState): boolean {
    let ok = false;
    try { ok = this.store.save(state, window.localStorage); } catch { ok = false; }
    this.storageAvailable.set(ok);
    return ok;
  }

  blank(keep: Partial<LocalState>): LocalState { return this.store.blank(keep); }
  defaults(): LocalState { return this.store.defaults(); }
  normalize(raw: unknown) { return this.store.normalize(raw); }
  toJSON(state: LocalState): string { return this.store.toJSON(state); }

  /** Apaga quita-v3 e as cópias antigas deste navegador. Só chamar após confirmação explícita. */
  eraseAll(): boolean {
    try { return this.store.eraseAll(window.localStorage); } catch { return false; }
  }

  applyAppearance(theme: LocalState['theme'], privacy: boolean): void {
    const root = document.documentElement;
    root.dataset['theme'] = theme;
    root.dataset['privacy'] = privacy ? 'on' : 'off';
    const dark = theme === 'dark' || (theme === 'auto' && window.matchMedia?.('(prefers-color-scheme: dark)').matches);
    // A cor da barra do navegador usa o fundo fixo do Quita Mobile Design Kit (verde é identidade permanente, sem cor por fase).
    document.querySelector('meta[name="theme-color"]')?.setAttribute('content', dark ? '#03110D' : '#F3F8F4');
  }
}
