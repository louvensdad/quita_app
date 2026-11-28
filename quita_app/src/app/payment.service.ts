import { HttpClient, HttpParams } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';

export interface PaymentRecord {
  id: string;
  debtId: string;
  amountCents: number;
  paidOn: string;
  source: 'MANUAL' | 'REVERSAL';
  status: 'RECORDED' | 'REVERSED';
  idempotencyKey: string;
  reversedPaymentId: string | null;
  createdAt: string;
}

export interface PaymentPage {
  items: PaymentRecord[];
  nextCursor: string | null;
}

@Injectable({ providedIn: 'root' })
export class PaymentService {
  private readonly http = inject(HttpClient);

  list(limit = 100, cursor?: string): Observable<PaymentPage> {
    let params = new HttpParams().set('limit', limit);
    if (cursor) params = params.set('cursor', cursor);
    return this.http.get<PaymentPage>('/api/v1/payments', { params });
  }

  record(debtId: string, amountCents: number, paidOn: string, idempotencyKey: string): Observable<PaymentRecord> {
    return this.http.post<PaymentRecord>(`/api/v1/debts/${encodeURIComponent(debtId)}/payments`,
      { amountCents, paidOn }, { headers: { 'Idempotency-Key': idempotencyKey } });
  }

  reverse(paymentId: string): Observable<PaymentRecord> {
    return this.http.post<PaymentRecord>(`/api/v1/payments/${encodeURIComponent(paymentId)}/reversal`, {});
  }
}
