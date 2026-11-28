import { HttpClient } from '@angular/common/http';
import { Injectable, inject, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';

/**
 * Guardar e investir: caixinhas com meta e movimentos manuais (guardar / retirar).
 * Sem sessão: chave própria `quita-guardar-v1`, fora de quita-v3, para não mexer no store.js verificado.
 * Com sessão: `/api/v1/savings` (centavos inteiros); o dono vem do token. Nada aqui movimenta dinheiro de verdade.
 */
export type GoalKind = 'reserva' | 'objetivo' | 'investimento';
/** Ids numéricos no aparelho, UUID na conta. Valores em reais na tela. */
export type SavingsId = number | string;
export interface SavingsGoal { id: SavingsId; name: string; kind: GoalKind; target: number; }
export interface SavingsMove { id: SavingsId; goalId: SavingsId; amount: number; iso: string; }
export interface SavingsPlan { monthly: number; rate: number; months: number; }
export interface SavingsState { version: 1; goals: SavingsGoal[]; moves: SavingsMove[]; plan: SavingsPlan; }

interface ApiView {
  goals: Array<{ id: string; name: string; kind: GoalKind; targetCents: number; savedCents: number }>;
  moves: Array<{ id: string; goalId: string; amountCents: number; movedOn: string }>;
  plan: { monthlyCents: number; monthlyRate: number; months: number };
}

export const SAVINGS_KEY = 'quita-guardar-v1';
const API = '/api/v1/savings';
const isoRe = /^\d{4}-\d{2}-\d{2}$/;
const r2 = (n: number) => Math.round(n * 100) / 100;
const cents = (n: number) => Math.round(n * 100);
const isNum = (n: unknown, min = 0, max = 1e10): n is number => typeof n === 'number' && Number.isFinite(n) && n >= min && n <= max;
const clean = (t: unknown, max: number) => String(t ?? '').replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, max);
const same = (a: SavingsId, b: SavingsId) => String(a) === String(b);

export function emptySavings(): SavingsState { return { version: 1, goals: [], moves: [], plan: { monthly: 0, rate: 0.8, months: 24 } }; }

/** Valida um estado vindo do armazenamento ou de um arquivo importado, copiando só campos conhecidos. */
export function normalizeSavings(raw: unknown): SavingsState | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const r = raw as Record<string, unknown>;
  if (r['version'] !== 1 || !Array.isArray(r['goals']) || !Array.isArray(r['moves'])) return null;
  const s = emptySavings(), ids = new Set<number>();
  for (const g of (r['goals'] as unknown[]).slice(0, 50)) {
    const x = g as Record<string, unknown>;
    if (!x || !Number.isFinite(x['id']) || ids.has(x['id'] as number)) continue;
    const name = clean(x['name'], 60); if (!name) continue;
    const kind = (['reserva', 'objetivo', 'investimento'] as const).find(k => k === x['kind']) ?? 'objetivo';
    ids.add(x['id'] as number);
    s.goals.push({ id: x['id'] as number, name, kind, target: isNum(x['target']) ? r2(x['target']) : 0 });
  }
  for (const m of (r['moves'] as unknown[]).slice(0, 20000)) {
    const x = m as Record<string, unknown>;
    if (!x || !Number.isFinite(x['id']) || !ids.has(x['goalId'] as number) || !isNum(Math.abs(x['amount'] as number), 0.01) || typeof x['iso'] !== 'string' || !isoRe.test(x['iso'])) continue;
    s.moves.push({ id: x['id'] as number, goalId: x['goalId'] as number, amount: r2(x['amount'] as number), iso: x['iso'] });
  }
  const p = r['plan'] as Record<string, unknown> | undefined;
  if (p) s.plan = { monthly: isNum(p['monthly']) ? r2(p['monthly']) : 0, rate: isNum(p['rate'], 0, 20) ? p['rate'] : 0.8, months: Number.isInteger(p['months']) && isNum(p['months'], 1, 600) ? p['months'] : 24 };
  return s;
}

/** Valor futuro com aporte no fim de cada mês: saldo[m] = saldo[m-1] * (1 + i) + aporte. */
export function project(start: number, monthly: number, ratePct: number, months: number): number[] {
  const i = ratePct / 100, pts = [r2(start)];
  let v = start;
  for (let m = 1; m <= months; m++) { v = v * (1 + i) + monthly; pts.push(r2(v)); }
  return pts;
}

/** Mensagem do servidor (envelope com `message`) ou um texto padrão. */
function apiError(e: unknown, fallback: string): string {
  const err = e as { status?: number; error?: { message?: string } };
  if (err?.status === 409 && err.error?.message) return err.error.message;
  if (err?.status === 401) return 'Sua sessão expirou. Entre novamente.';
  return fallback;
}

@Injectable({ providedIn: 'root' })
export class SavingsService {
  private readonly http = inject(HttpClient);
  /** 'account' depois de useAccount(): lê e grava na API em vez do aparelho. */
  readonly mode = signal<'local' | 'account'>('local');
  readonly loading = signal(false);
  readonly loadError = signal('');
  readonly state = signal<SavingsState>(this.readLocal());

  /** Estado salvo neste aparelho, mesmo em modo conta (usado para enviar à conta). */
  readLocal(): SavingsState {
    try { const raw = window.localStorage.getItem(SAVINGS_KEY); return (raw && normalizeSavings(JSON.parse(raw))) || emptySavings(); } catch { return emptySavings(); }
  }
  private writeLocal(next: SavingsState): boolean {
    this.state.set(next);
    try { window.localStorage.setItem(SAVINGS_KEY, JSON.stringify(next)); return true; } catch { return false; }
  }
  private get account(): boolean { return this.mode() === 'account'; }

  /** Passa a usar a conta. As caixinhas do aparelho continuam guardadas e podem ser enviadas pela sincronização. */
  useAccount(): Promise<void> { this.mode.set('account'); this.state.set(emptySavings()); return this.reload(); }
  async reload(): Promise<void> {
    if (!this.account) { this.state.set(this.readLocal()); return; }
    this.loading.set(true);
    try {
      const v = await firstValueFrom(this.http.get<ApiView>(API));
      this.state.set({
        version: 1,
        goals: v.goals.map(g => ({ id: g.id, name: g.name, kind: g.kind, target: g.targetCents / 100 })),
        moves: v.moves.map(m => ({ id: m.id, goalId: m.goalId, amount: m.amountCents / 100, iso: m.movedOn })),
        plan: { monthly: v.plan.monthlyCents / 100, rate: v.plan.monthlyRate, months: v.plan.months }
      });
      this.loadError.set('');
    } catch (e) { this.loadError.set(apiError(e, 'Não foi possível carregar as caixinhas da conta.')); }
    finally { this.loading.set(false); }
  }

  saved(goalId: SavingsId): number { return r2(this.state().moves.filter(m => same(m.goalId, goalId)).reduce((a, m) => a + m.amount, 0)); }
  total(): number { return r2(this.state().moves.reduce((a, m) => a + m.amount, 0)); }
  targetTotal(): number { return r2(this.state().goals.reduce((a, g) => a + g.target, 0)); }

  /** Devolve a caixinha criada, ou uma mensagem de erro. */
  async addGoal(name: string, kind: GoalKind, target: number): Promise<SavingsGoal | string> {
    name = clean(name, 60); target = Math.max(0, r2(target));
    if (!this.account) {
      const s = this.state(), goal: SavingsGoal = { id: Date.now(), name, kind, target };
      return this.writeLocal({ ...s, goals: [...s.goals, goal] }) ? goal : 'O navegador não conseguiu salvar.';
    }
    try {
      const g = await firstValueFrom(this.http.post<{ id: string; name: string; kind: GoalKind; targetCents: number }>(API + '/goals', { name, kind, targetCents: cents(target) }));
      const goal: SavingsGoal = { id: g.id, name: g.name, kind: g.kind, target: g.targetCents / 100 };
      this.state.update(s => ({ ...s, goals: [...s.goals, goal] }));
      return goal;
    } catch (e) { return apiError(e, 'Não foi possível criar a caixinha na conta.'); }
  }
  async removeGoal(id: SavingsId): Promise<string | null> {
    const drop = (s: SavingsState) => ({ ...s, goals: s.goals.filter(g => !same(g.id, id)), moves: s.moves.filter(m => !same(m.goalId, id)) });
    if (!this.account) return this.writeLocal(drop(this.state())) ? null : 'O navegador não conseguiu salvar.';
    try { await firstValueFrom(this.http.delete<void>(`${API}/goals/${encodeURIComponent(String(id))}`)); this.state.update(drop); return null; }
    catch (e) { return apiError(e, 'Não foi possível excluir a caixinha.'); }
  }
  /** amount > 0 guarda, < 0 retira. Retirada não pode passar do que está guardado. A chave evita gravar duas vezes. */
  async move(goalId: SavingsId, amount: number, iso: string, key: string): Promise<string | null> {
    amount = r2(amount);
    if (!this.state().goals.some(g => same(g.id, goalId)) || !amount) return 'Escolha a caixinha e um valor.';
    if (amount < 0 && this.saved(goalId) + amount < -0.005) return 'Não dá para retirar mais do que está guardado nesta caixinha.';
    if (!this.account) {
      const s = this.state();
      return this.writeLocal({ ...s, moves: [...s.moves, { id: Date.now() + Math.random(), goalId, amount, iso }] }) ? null : 'O navegador não conseguiu salvar.';
    }
    try {
      const m = await firstValueFrom(this.http.post<{ id: string; goalId: string; amountCents: number; movedOn: string }>(`${API}/goals/${encodeURIComponent(String(goalId))}/moves`,
        { amountCents: cents(amount), movedOn: iso }, { headers: { 'Idempotency-Key': key } }));
      this.state.update(s => s.moves.some(x => same(x.id, m.id)) ? s : ({ ...s, moves: [...s.moves, { id: m.id, goalId: m.goalId, amount: m.amountCents / 100, iso: m.movedOn }] }));
      return null;
    } catch (e) { return apiError(e, 'Não foi possível registrar na conta. Tente de novo.'); }
  }
  async undoMove(id: SavingsId): Promise<string | null> {
    const m = this.state().moves.find(x => same(x.id, id));
    if (!m) return null;
    if (m.amount > 0 && this.saved(m.goalId) - m.amount < -0.005) return 'Desfazer deixaria a caixinha negativa. Desfaça antes as retiradas feitas depois.';
    const drop = (s: SavingsState) => ({ ...s, moves: s.moves.filter(x => !same(x.id, id)) });
    if (!this.account) return this.writeLocal(drop(this.state())) ? null : 'O navegador não conseguiu salvar.';
    try { await firstValueFrom(this.http.delete<void>(`${API}/moves/${encodeURIComponent(String(id))}`)); this.state.update(drop); return null; }
    catch (e) { return apiError(e, 'Não foi possível desfazer.'); }
  }
  async setPlan(plan: SavingsPlan): Promise<string | null> {
    const p = { monthly: Math.max(0, r2(plan.monthly)), rate: Math.min(20, Math.max(0, plan.rate)), months: Math.min(600, Math.max(1, Math.round(plan.months))) };
    if (!this.account) return this.writeLocal({ ...this.state(), plan: p }) ? null : 'O navegador não conseguiu salvar.';
    try {
      const r = await firstValueFrom(this.http.put<{ monthlyCents: number; monthlyRate: number; months: number }>(API + '/plan', { monthlyCents: cents(p.monthly), monthlyRate: p.rate, months: p.months }));
      this.state.update(s => ({ ...s, plan: { monthly: r.monthlyCents / 100, rate: r.monthlyRate, months: r.months } }));
      return null;
    } catch (e) { return apiError(e, 'Não foi possível salvar o plano na conta.'); }
  }
  /** Só para o aparelho (importar um arquivo do Quita). */
  replaceLocal(next: SavingsState): boolean { if (this.account) { try { window.localStorage.setItem(SAVINGS_KEY, JSON.stringify(next)); return true; } catch { return false; } } return this.writeLocal(next); }
  /** Apaga só a cópia do aparelho. */
  eraseLocal(): void { try { window.localStorage.removeItem(SAVINGS_KEY); } catch { /* nada a apagar */ } if (!this.account) this.state.set(emptySavings()); }
  /** Depois de apagar os dados da conta. */
  clearAccount(): void { if (this.account) this.state.set(emptySavings()); }

  /** Caixinhas do aparelho no formato de importação da conta (importKey estável: não duplica se enviar de novo). */
  importPayload(): { savingsGoals: Array<{ importKey: string; name: string; kind: GoalKind; targetCents: number }>; savingsMoves: Array<{ importKey: string; goalImportKey: string; amountCents: number; movedOn: string }> } {
    const s = this.readLocal();
    return {
      savingsGoals: s.goals.map(g => ({ importKey: `local:goal:${g.id}`, name: g.name, kind: g.kind, targetCents: cents(g.target) })),
      savingsMoves: s.moves.map(m => ({ importKey: `local:move:${m.id}`, goalImportKey: `local:goal:${m.goalId}`, amountCents: cents(m.amount), movedOn: m.iso }))
    };
  }
}
