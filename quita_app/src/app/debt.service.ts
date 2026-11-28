import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { map, Observable } from 'rxjs';
import { Debt } from './plan.service';

interface DebtResource {
  id: string;
  creditor: string;
  name: string;
  balanceCents: number;
  monthlyRate: number | null;
  minimumCents: number;
  dueDay: number | null;
  essentialRisk: boolean;
  status: string;
  version: number;
  confirmedAt: string | null;
}

export interface NewDebt {
  creditor: string;
  name: string;
  balanceCents: number;
  monthlyRate: number | null;
  minimumCents: number;
  dueDay: number | null;
  essentialRisk: boolean;
}

/** Ajuste de saldo registrado na conta. deltaCents é novo menos anterior. Não é pagamento. */
export interface BalanceAdjustmentRecord {
  id: string;
  debtId: string;
  previousCents: number;
  newCents: number;
  deltaCents: number;
  adjustedOn: string;
  createdAt: string;
  source: 'MANUAL' | 'REVERSAL';
  status: 'RECORDED' | 'REVERSED';
  reversesId: string | null;
  reversedById: string | null;
}

@Injectable({ providedIn: 'root' })
export class DebtService {
  private readonly http = inject(HttpClient);

  list(): Observable<Debt[]> {
    return this.http.get<DebtResource[]>('/api/v1/debts').pipe(map(rows => rows.map(row => this.toDebt(row))));
  }

  create(debt: NewDebt): Observable<Debt> {
    return this.http.post<DebtResource>('/api/v1/debts', debt).pipe(map(row => this.toDebt(row)));
  }

  /** Corrige o cadastro com controle de concorrência (If-Match com a versão lida). */
  update(id: string, version: number, debt: NewDebt): Observable<Debt> {
    return this.http.patch<DebtResource>(`/api/v1/debts/${encodeURIComponent(id)}`, debt, { headers: { 'If-Match': `"${version}"` } }).pipe(map(row => this.toDebt(row)));
  }

  /** O usuário declara que conferiu o saldo hoje. */
  confirmBalance(id: string): Observable<Debt> {
    return this.http.post<DebtResource>(`/api/v1/debts/${encodeURIComponent(id)}/confirm-balance`, {}).pipe(map(row => this.toDebt(row)));
  }

  /** Ajusta o saldo informado pelo credor: grava o ajuste e devolve a dívida já com o saldo novo e confirmado hoje. */
  adjustBalance(id: string, version: number, newBalanceCents: number, idempotencyKey: string): Observable<{ adjustment: BalanceAdjustmentRecord; debt: Debt }> {
    return this.http.post<{ adjustment: BalanceAdjustmentRecord; debt: DebtResource }>(`/api/v1/debts/${encodeURIComponent(id)}/balance-adjustments`, { newBalanceCents },
      { headers: { 'If-Match': `"${version}"`, 'Idempotency-Key': idempotencyKey } }).pipe(map(r => ({ adjustment: r.adjustment, debt: this.toDebt(r.debt) })));
  }

  /** Desfaz o ajuste mais recente da dívida, se o saldo não mudou depois dele. A reversão fica ligada ao original. */
  reverseAdjustment(id: string): Observable<{ adjustment: BalanceAdjustmentRecord; debt: Debt }> {
    return this.http.post<{ adjustment: BalanceAdjustmentRecord; debt: DebtResource }>(`/api/v1/balance-adjustments/${encodeURIComponent(id)}/reversal`, {})
      .pipe(map(r => ({ adjustment: r.adjustment, debt: this.toDebt(r.debt) })));
  }

  listAdjustments(limit = 100): Observable<BalanceAdjustmentRecord[]> {
    return this.http.get<BalanceAdjustmentRecord[]>('/api/v1/balance-adjustments', { params: { limit } });
  }

  /** Arquiva a dívida na conta (DELETE marca como removida; pagamentos históricos ficam). */
  archive(id: string): Observable<void> {
    return this.http.delete<void>(`/api/v1/debts/${encodeURIComponent(id)}`);
  }

  private toDebt(row: DebtResource): Debt {
    return {
      id: row.id,
      name: row.name,
      creditor: row.creditor,
      balance: row.balanceCents / 100,
      rate: row.monthlyRate,
      minimum: row.minimumCents / 100,
      essential: row.essentialRisk,
      dueDay: row.dueDay,
      confirmedAt: row.confirmedAt,
      version: row.version
    };
  }
}
