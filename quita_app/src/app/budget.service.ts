import { HttpClient, HttpHeaders, HttpResponse } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';

export interface BudgetData {
  incomeCents: number;
  essentialsCents: number;
  reserveCents: number;
  payDay: number | null;
  version: number;
}

export interface BudgetInput {
  incomeCents: number;
  essentialsCents: number;
  reserveCents: number;
  payDay: number | null;
}

@Injectable({ providedIn: 'root' })
export class BudgetService {
  private readonly http = inject(HttpClient);

  get(): Observable<HttpResponse<BudgetData>> {
    return this.http.get<BudgetData>('/api/v1/budget', { observe: 'response' });
  }

  create(input: BudgetInput): Observable<HttpResponse<BudgetData>> {
    return this.http.put<BudgetData>('/api/v1/budget', input, {
      observe: 'response', headers: new HttpHeaders({ 'If-None-Match': '*' })
    });
  }

  update(input: BudgetInput, version: number): Observable<HttpResponse<BudgetData>> {
    return this.http.put<BudgetData>('/api/v1/budget', input, {
      observe: 'response', headers: new HttpHeaders({ 'If-Match': `"${version}"` })
    });
  }
}
