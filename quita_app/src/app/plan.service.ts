import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { map, Observable } from 'rxjs';

export interface Debt { id: number | string; name: string; creditor?: string; balance: number; rate: number | null; minimum: number; essential: boolean; dueDay?: number | null; confirmedAt?: string | null; version?: number; }
export interface FirstMonth { poolCents: number; payments: Array<{ id: number; name: string; amountCents: number }>; }
export interface MonthRow { month: number; paidCents: number; interestCents: number; interestPortionCents: number; principalPortionCents: number; balanceCents: number; }
export interface PlanResult {
  months: number; interestCents: number; totalPaidCents: number; ok: boolean; assumed: number[]; engine: string; horizon: number;
  firstMonth?: FirstMonth | null; pointsCents?: number[]; schedule?: MonthRow[];
}
export interface PlanRequest { debts: Array<{id:number;name:string;balanceCents:number;rate:number|null;minimumCents:number;essential:boolean}>; budgetCents: number; method: 'snow' | 'avalanche'; unknownRate?: number; extraCents?: number; shockCents?: number; }
export interface AgreementProjection { months: number; ok: boolean; cost: number; entry?: number; }
export interface AgreementComparison { base: AgreementProjection; installment?: AgreementProjection; cash?: AgreementProjection; }
export interface ImpliedRateResponse { monthlyRatePercent: number | null; }
export interface TightRow { id: number; name: string; essential: boolean; need: number; give: number; status: 'full' | 'partial' | 'none'; }
export interface TightAllocation { rows: TightRow[]; left: number; totalNeed: number; shortfall: number; }
export interface LocalEngineResult { events: Array<{ id: number; name: string; month: number }>; months: number; interest: number; totalPaid: number; ok: boolean; assumed: number[]; engine: string; horizon: number; points: number[]; firstMonth: { pool: number; payments: Array<{ id: number; name: string; amount: number }> } | null; schedule: Array<{ month: number; paid: number; interest: number; interestPortion: number; principalPortion: number; balance: number }>; }
export interface EngineDebt { id:number; name:string; balance:number; rate:number|null; minimum:number; essential:boolean; day?: number; confirmedAt?: string | null; }
export interface LocalAgreement { entry:number; parcel:number; installments:number; cash:number; }
export interface ModelAlert { id: string; level: 'danger' | 'warn' | 'info'; title: string; text: string; action?: { go?: string; act?: string; id?: number; label: string }; }
export interface ModelConfidence { level: 'exemplo' | 'baixa' | 'media' | 'alta'; label: string; reasons: string[]; }
/** Subconjunto do estado v3 que model.js lê. */
export interface ModelState { demo: boolean; income: number; expenses: number; reserve: number; budget: number; incomeDay?: number | null; debts: EngineDebt[]; history: Array<{ debtId: number | null; kind: 'payment' | 'adjustment'; iso: string; amount: number }>; }
declare global { interface Window {
  QuitaEngine?: {
    simulate: (debts: EngineDebt[], budget: number, method: 'snow'|'avalanche', options: {unknownRate?:number;extra?:number;shock?:number;adjustments?:Array<{from:number;to:number;amount:number}>}) => LocalEngineResult;
    compareAgreement: (debts: EngineDebt[], debtId:number, agreement:LocalAgreement, budget:number, method:'snow'|'avalanche', options?: {unknownRate?:number}) => AgreementComparison;
    impliedRate: (presentValue:number, payment:number, installments:number) => number | null;
    allocateTight: (debts: EngineDebt[], available: number, hyp?: number) => TightAllocation;
    order: (debts: EngineDebt[], method: 'snow'|'avalanche', hyp?: number) => EngineDebt[];
    diagnose: (debts: EngineDebt[], hyp?: number) => Array<{ id: number; monthlyInterest: number; rateKnown: boolean; minimumCoversInterest: boolean }>;
    known: (debt: EngineDebt) => boolean;
    VERSION: string;
  };
  QuitaModel?: {
    alerts: (state: ModelState, now?: Date) => ModelAlert[];
    confidence: (state: ModelState, now?: Date) => ModelConfidence;
    ics: (state: { debts: EngineDebt[] }, now?: Date, opts?: { values?: boolean }) => string;
    endLabel: (months: number, now?: Date) => string;
    nextDue: (day: number, now?: Date) => { date: Date; days: number };
    calendar: (state: ModelState, y: number, m: number) => { y: number; m: number; dim: number; days: Record<string, Array<{ type: 'due' | 'income'; debtId?: number; name: string; amount: number; essential?: boolean }>>; weeks: number[]; heaviest: number; firstWeekday: number };
    paidThisMonth: (state: ModelState, debtId: number, now?: Date) => number;
    MONTHS_FULL: string[];
    STALE_DAYS: number;
    daysSince: (iso: string | null, now?: Date) => number | null;
  };
} }

@Injectable({ providedIn: 'root' })
export class PlanService {
  private readonly http = inject(HttpClient);

  /** Motor de referência (engine.js), equivalente ao motor Java (teste de 300 casos). */
  get E() { return this.engine; }

  private get engine() {
    const engine = window.QuitaEngine;
    if (!engine) throw new Error('Motor local não carregado');
    return engine;
  }

  get model() {
    const model = window.QuitaModel;
    if (!model) throw new Error('Regras locais não carregadas');
    return model;
  }

  preview(request: PlanRequest): Observable<PlanResult> {
    return this.http.post<PlanResult>('/api/v1/plans/preview', request).pipe(map(result => ({ ...result, firstMonth: result.firstMonth ?? null })));
  }

  impliedRate(presentValueCents: number, paymentCents: number, installments: number): Observable<ImpliedRateResponse> {
    return this.http.post<ImpliedRateResponse>('/api/v1/plans/implied-rate', { presentValueCents, paymentCents, installments });
  }

  impliedRateLocal(presentValueCents: number, paymentCents: number, installments: number): number | null {
    return this.engine.impliedRate(presentValueCents / 100, paymentCents / 100, installments);
  }

  compareAgreementLocal(debts: Debt[], debtId: number, agreement: LocalAgreement, budget: number, method: 'snow'|'avalanche', unknownRate?: number): AgreementComparison {
    return this.engine.compareAgreement(this.toEngine(debts), debtId, agreement, budget, method, { unknownRate });
  }

  allocateTightLocal(debts: Debt[], available: number, unknownRate?: number): TightAllocation {
    return this.engine.allocateTight(this.toEngine(debts), available, unknownRate);
  }

  previewLocal(request: PlanRequest): PlanResult {
    const result = this.engine.simulate(request.debts.map(d => ({ id:d.id, name:d.name, balance:d.balanceCents/100, rate:d.rate, minimum:d.minimumCents/100, essential:d.essential })), request.budgetCents/100, request.method, { unknownRate:request.unknownRate, extra:(request.extraCents ?? 0)/100, shock:(request.shockCents ?? 0)/100 });
    const cents = (value: number) => Math.round(value * 100);
    return {
      months:result.months, interestCents:cents(result.interest), totalPaidCents:cents(result.totalPaid), ok:result.ok, assumed:result.assumed, engine:result.engine, horizon:result.horizon,
      pointsCents: result.points.map(cents),
      schedule: result.schedule.map(row => ({ month: row.month, paidCents: cents(row.paid), interestCents: cents(row.interest), interestPortionCents: cents(row.interestPortion), principalPortionCents: cents(row.principalPortion), balanceCents: cents(row.balance) })),
      firstMonth: result.firstMonth ? { poolCents: cents(result.firstMonth.pool), payments: result.firstMonth.payments.map(p => ({ id: p.id, name: p.name, amountCents: cents(p.amount) })) } : null
    };
  }

  /** Ids do motor são a posição + 1, para que ids de texto (UUID da API) também funcionem. */
  toEngine(debts: Debt[]): EngineDebt[] {
    return debts.map((debt, index) => ({ id:index + 1, name:debt.name, balance:debt.balance, rate:debt.rate, minimum:debt.minimum, essential:debt.essential, day: debt.dueDay ?? undefined, confirmedAt: debt.confirmedAt ?? null }));
  }
}
