import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';

export interface SavedPlan { id: string; version: number; method: 'snow' | 'avalanche'; budgetCents: number; unknownRate: number | null; engineVersion: string; createdAt: string; result: { months: number; ok: boolean; interestCents: number; totalPaidCents: number; assumed: number[] }; }
export interface ScenarioParams { name: string; method: 'snow' | 'avalanche'; budgetCents: number; extraCents?: number; shockCents?: number; unknownRate?: number; adjustments?: Array<{ from: number; to: number; amountCents: number }>; }
export interface SavedScenario { id: string; name: string; parameters: ScenarioParams; result: { months: number; ok: boolean; interestCents: number; totalPaidCents: number }; createdAt: string; }
export interface Consent { id: string; purpose: string; termsVersion: string; grantedAt: string; revokedAt: string | null; }
export interface ImportPayload {
  budget: { incomeCents: number; essentialsCents: number; reserveCents: number; payDay: number | null } | null;
  debts: Array<{ importKey: string; name: string; creditor?: string; balanceCents: number; monthlyRate: number | null; minimumCents: number; dueDay: number | null; essentialRisk: boolean; confirmedAt: string | null }>;
  payments: Array<{ importKey: string; debtImportKey: string; amountCents: number; paidOn: string }>;
  savingsGoals?: Array<{ importKey: string; name: string; kind: 'reserva' | 'objetivo' | 'investimento'; targetCents: number }>;
  savingsMoves?: Array<{ importKey: string; goalImportKey: string; amountCents: number; movedOn: string }>;
}
export interface ImportReport { debtsCreated: number; debtsExisting: number; paymentsCreated: number; paymentsExisting: number; paymentsWithoutDebt: number; budget: string; applied: boolean; goalsCreated: number; goalsExisting: number; movesCreated: number; movesExisting: number; }

export type ConnectionStatus = 'NAO_CONECTADO' | 'AGUARDANDO_CONSENTIMENTO' | 'CONECTADO' | 'ATUALIZANDO' | 'DESATUALIZADO' | 'ERRO' | 'EXPIRADO' | 'REVOGADO';
export interface ConnectionItem { id: string; provider: string; institution: string; status: ConnectionStatus; lastSyncAt: string | null; consentExpiresAt: string | null; lastError: string | null; updatedAt: string; }
export interface ConnectionsView { providers: Array<{ id: string; name: string; environment: string }>; connections: ConnectionItem[]; note: string; }
export interface Explanation { source: string; engineVersion: string; summary: string; steps: Array<{ position: number; name: string; reason: string; payoffMonth: number | null }>; warnings: string[]; limits: string[]; assistant: { available: boolean; reason: string }; }

/** 2026-11-25: o envio passou a incluir as caixinhas. Autorizações de versões anteriores precisam ser renovadas. */
export const DATA_SYNC_TERMS = '2026-11-25';
export const ERASE_CONFIRMATION = 'APAGAR MEUS DADOS';

/** Planos e cenários salvos, consentimentos e portabilidade de dados da conta. */
@Injectable({ providedIn: 'root' })
export class AccountDataService {
  private readonly http = inject(HttpClient);
  savePlan(method: 'snow' | 'avalanche', budgetCents: number, unknownRate: number): Observable<SavedPlan> { return this.http.post<SavedPlan>('/api/v1/plans', { method, budgetCents, unknownRate }); }
  currentPlan(): Observable<SavedPlan> { return this.http.get<SavedPlan>('/api/v1/plans/current'); }
  scenarios(): Observable<SavedScenario[]> { return this.http.get<SavedScenario[]>('/api/v1/scenarios'); }
  saveScenario(params: ScenarioParams): Observable<SavedScenario> { return this.http.post<SavedScenario>('/api/v1/scenarios', params); }
  deleteScenario(id: string): Observable<void> { return this.http.delete<void>(`/api/v1/scenarios/${encodeURIComponent(id)}`); }
  consents(): Observable<Consent[]> { return this.http.get<Consent[]>('/api/v1/consents'); }
  grantSync(): Observable<Consent> { return this.http.post<Consent>('/api/v1/consents', { purpose: 'DATA_SYNC', termsVersion: DATA_SYNC_TERMS }); }
  revoke(id: string): Observable<void> { return this.http.delete<void>(`/api/v1/consents/${encodeURIComponent(id)}`); }
  exportAll(): Observable<unknown> { return this.http.get('/api/v1/data/export'); }
  previewImport(payload: ImportPayload): Observable<ImportReport> { return this.http.post<ImportReport>('/api/v1/data/import/preview', payload); }
  importData(payload: ImportPayload): Observable<ImportReport> { return this.http.post<ImportReport>('/api/v1/data/import', payload); }
  connections(): Observable<ConnectionsView> { return this.http.get<ConnectionsView>('/api/v1/connections'); }
  startConnection(provider: string, institution: string): Observable<{ connection: ConnectionItem; redirectUrl: string }> { return this.http.post<{ connection: ConnectionItem; redirectUrl: string }>('/api/v1/connections/consent', { provider, institution }); }
  revokeConnection(id: string): Observable<void> { return this.http.delete<void>(`/api/v1/connections/${encodeURIComponent(id)}`); }
  explain(method: 'snow' | 'avalanche', budgetCents: number): Observable<Explanation> { return this.http.post<Explanation>('/api/v1/explanations', { method, budgetCents }); }
  eraseAll(): Observable<void> { return this.http.request<void>('DELETE', '/api/v1/data', { body: { confirmation: ERASE_CONFIRMATION } }); }
}
