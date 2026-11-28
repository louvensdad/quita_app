import { Component, ElementRef, ViewChild, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Debt, EngineDebt, LocalEngineResult, ModelAlert, ModelConfidence, ModelState, PlanService } from './plan.service';
import { OidcAuthService } from './oidc-auth.service';
import { BalanceAdjustmentRecord, DebtService } from './debt.service';
import { BudgetInput, BudgetService } from './budget.service';
import { PaymentRecord, PaymentService } from './payment.service';
import { LocalState, LocalStateService } from './local-state.service';
import { AccountDataService, ConnectionItem, ConnectionsView, Explanation, Consent, DATA_SYNC_TERMS, ERASE_CONFIRMATION, ImportPayload, ImportReport, SavedPlan, SavedScenario } from './account-data.service';
import { IconComponent, MarkComponent } from './icon.component';
import { GoalKind, SavingsGoal, SavingsId, SavingsMove, SavingsService, SavingsState, normalizeSavings, project } from './savings.service';

type Screen = 'home' | 'debts' | 'plan' | 'lab' | 'negotiate' | 'calendar' | 'budget' | 'save' | 'accounts' | 'settings';
/** Fase da jornada: define a paleta do app (no aperto, saindo, venceu). */
export type Phase = 'aperto' | 'saindo' | 'venceu';
export const PHASES: Record<Phase, { label: string; icon: string }> = {
  aperto: { label: 'No aperto', icon: 'alert' }, saindo: { label: 'Saindo das dívidas', icon: 'trend' }, venceu: { label: 'Venceu as dívidas', icon: 'spark' }
};
const PHASE_KEY = 'quita-cores-fase';
type Method = 'snow' | 'avalanche';
type DebtFilter = 'all' | 'ok' | 'late' | 'paid' | 'unconfirmed';
type Theme = LocalState['theme'];
type Dialog = 'debt' | 'pay' | 'detail' | 'tight' | 'fab' | 'more' | 'palette' | 'wizard' | 'confirm' | 'adjust' | 'alerts' | null;
interface ConfirmBox { title: string; text: string; label: string; danger: boolean; backup: boolean; run: () => void; }
interface Command { icon: string; label: string; run: () => void; }
interface LabEvent { id: number; kind: 'in' | 'out'; amount: number; from: number; len: number; }
interface Scenario { monthly: number; extra: number; method: Method; events: LabEvent[]; }
interface Series { name: string; points: number[]; color: string; dash?: boolean; }
interface LocalScenario { id: number; name: string; monthly: number; method: Method; extra: number; events: Array<{ label: string; amount: number; from: number; to: number }>; }
export interface Chart {
  id: string; label: string; W: number; H: number; L: number; R: number; T: number; B: number; n: number; max: number;
  grid: Array<{ y: number; label: string }>; xt: Array<{ x: number; label: string; anchor: string }>;
  paths: Array<{ d: string; area: string | null; color: string; width: number; dash: boolean }>;
  series: Series[]; rows: Array<{ label: string; values: Array<number | undefined> }>;
}
interface Derived {
  total: number; mins: number; avail: number; margin: number; paid: number; unknown: number;
  sim: LocalEngineResult; snow: LocalEngineResult; aval: LocalEngineResult; conf: ModelConfidence; alerts: ModelAlert[];
}

export const PAGES: Record<Screen, [string, string]> = {
  home: ['Hoje', 'home'], debts: ['Dívidas', 'debts'], plan: ['Plano', 'plan'], lab: ['Simular', 'lab'], negotiate: ['Negociar', 'negotiate'],
  calendar: ['Calendário', 'calendar'], budget: ['Orçamento', 'budget'], save: ['Guardar', 'piggy'], accounts: ['Conexões', 'link'], settings: ['Meu espaço', 'user']
};
const GROUPS: Array<[string, Screen[]]> = [['', ['home']], ['Organizar', ['debts', 'budget', 'save', 'calendar']], ['Decidir', ['plan', 'lab', 'negotiate']], ['Você', ['accounts', 'settings']]];
const brlFormat = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
const money = (n: number) => brlFormat.format(Number.isFinite(n) ? n : 0);
const num = (n: number, d = 2) => n.toLocaleString('pt-BR', { minimumFractionDigits: 0, maximumFractionDigits: d });
const pct = (n: number) => num(n, 2) + '%';
const r2 = (n: number) => Math.round(n * 100) / 100;
function localIsoDate(date = new Date()): string { return new Date(date.getTime() - date.getTimezoneOffset() * 60_000).toISOString().slice(0, 10); }
function niceMax(v: number): number { if (v <= 0) return 1; const p = Math.pow(10, Math.floor(Math.log10(v))); const f = v / p; return (f <= 1 ? 1 : f <= 2 ? 2 : f <= 2.5 ? 2.5 : f <= 5 ? 5 : 10) * p; }
const short = (v: number) => { const a = Math.abs(v); return a >= 1000 ? (v / 1000).toLocaleString('pt-BR', { maximumFractionDigits: a >= 10000 ? 0 : 1 }) + ' mil' : num(v, 0); };

@Component({ selector: 'quita-root', standalone: true, imports: [CommonModule, FormsModule, IconComponent, MarkComponent], templateUrl: './app.component.html' })
export class AppComponent {
  private readonly api = inject(PlanService);
  private readonly debtApi = inject(DebtService);
  private readonly budgetApi = inject(BudgetService);
  private readonly paymentApi = inject(PaymentService);
  private readonly account = inject(AccountDataService);
  readonly auth = inject(OidcAuthService);
  readonly local = inject(LocalStateService);
  readonly sv = inject(SavingsService);
  readonly PHASES = PHASES;
  readonly phaseOrder: Phase[] = ['aperto', 'saindo', 'venceu'];
  readonly phaseColors = signal(this.readPhasePref());
  goalForm = { name: '', kind: 'objetivo' as GoalKind, target: null as number | null };
  moveForm = { goalId: '', dir: 'in' as 'in' | 'out', amount: null as number | null, date: localIsoDate() };
  simForm = { start: 0, ...this.sv.state().plan };
  readonly saveMessage = signal('');
  readonly svBusy = signal(false);
  private moveKey = { sig: '', key: '' };
  @ViewChild('dlg') private dlgRef?: ElementRef<HTMLDialogElement>;

  readonly PAGES = PAGES;
  readonly GROUPS = GROUPS;
  readonly money = money;
  readonly num = num;
  readonly pct = pct;
  readonly Math = Math;
  readonly moreScreens: Screen[] = ['save', 'calendar', 'lab', 'negotiate', 'accounts', 'settings'];
  readonly eraseConfirmation = ERASE_CONFIRMATION;
  readonly termsVersion = DATA_SYNC_TERMS;
  readonly todayIso = localIsoDate();
  readonly now = new Date();
  readonly narrow = typeof window !== 'undefined' && window.innerWidth < 760;

  /** Estado local (quita-v3). Em modo conta, guarda só preferências e não é enviado sem autorização. */
  private localState: LocalState = this.local.load();
  readonly accountMode = signal(this.auth.authenticated());
  readonly demo = signal(!this.auth.authenticated() && this.localState.demo);
  readonly theme = signal<Theme>(this.localState.theme);
  readonly privacy = signal(this.localState.privacy);
  profileName = this.localState.name;

  readonly debts = signal<Debt[]>(this.auth.authenticated() ? [] : this.fromLocalDebts(this.localState));
  readonly page = signal<Screen>('home');
  readonly dialog = signal<Dialog>(null);
  readonly d = signal<Derived | null>(null);
  readonly debtFilter = signal<DebtFilter>('all');
  readonly homeChart = signal<'line' | 'mix'>('line');
  readonly toasts = signal<Array<{ id: number; text: string }>>([]);
  readonly chartCursor = signal<Record<string, number>>({});
  monthly = this.auth.authenticated() ? 0 : this.localState.budget;
  readonly method = signal<Method>(this.localState.method);
  unknownRate = this.localState.unknownRate;
  income = this.auth.authenticated() ? 0 : this.localState.income;
  expenses = this.auth.authenticated() ? 0 : this.localState.expenses;
  reserve = this.auth.authenticated() ? 0 : this.localState.reserve;
  incomeDay: number | null = this.auth.authenticated() ? null : this.localState.incomeDay;
  private budgetVersion: number | null = null;
  readonly apiConnected = signal(false);
  readonly error = signal('');

  form = { id: null as number | string | null, name: '', balance: null as number | null, minimum: null as number | null, rate: null as number | null, unknown: false, day: 10 as number | null, essential: false };
  calc = { pv: null as number | null, pmt: null as number | null, n: null as number | null };
  readonly formMessage = signal('');
  readonly saving = signal(false);
  readonly selected = signal<Debt | null>(null);
  payAmount = 0; payDate = localIsoDate();
  readonly payKey = signal('');
  private readonly pendingPayments = new Map<string, { amount: number; paidOn: string; key: string }>();
  readonly payments = signal<PaymentRecord[]>([]);
  readonly balanceAdjustments = signal<BalanceAdjustmentRecord[]>([]);
  private adjustKey = '';
  readonly nextPaymentCursor = signal<string | null>(null);
  scenario: Scenario = { monthly: this.monthly, extra: 0, method: this.method(), events: [] };
  scenarioName = '';
  readonly accountScenarios = signal<SavedScenario[]>([]);
  readonly localScenarios = signal<LocalScenario[]>([]);
  readonly presets: Array<[string, Omit<LabEvent, 'id'>]> = [
    ['Bico de R$ 200 por 3 meses', { kind: 'in', amount: 200, from: 1, len: 3 }], ['Imprevisto de R$ 400 no mês 1', { kind: 'out', amount: 400, from: 1, len: 1 }],
    ['Mais R$ 100 por mês', { kind: 'in', amount: 100, from: 1, len: 600 }], ['Menos R$ 500 por 2 meses', { kind: 'out', amount: 500, from: 2, len: 2 }]
  ];
  neg = { id: '', cash: null as number | null, entry: null as number | null, installments: 12, parcel: null as number | null };
  negMessageText = '';
  readonly negQuestions: Array<[string, string]> = [
    ['Qual é o valor final para encerrar a dívida?', 'Peça o saldo de quitação e todos os custos por escrito.'], ['O que acontece se uma parcela atrasar?', 'Confira se o desconto some e quais multas passam a valer.'],
    ['A proposta resolve o contrato inteiro?', 'Confirme o que será quitado e que você receberá o comprovante de quitação.'], ['Posso quitar antes e ter desconto nos juros?', 'Pergunte pela redução proporcional de juros na antecipação.']
  ];
  calOffset = 0; icsValues = false;
  varIncome = '';
  readonly budgetMessage = signal('');
  readonly savedPlan = signal<SavedPlan | null>(null);
  readonly consents = signal<Consent[]>([]);
  readonly canInstall = signal(false);
  readonly confirmBox = signal<ConfirmBox | null>(null);
  adjustValue: number | null = null;
  readonly adjustMessage = signal('');
  private deferredInstall: { prompt(): Promise<unknown> } | null = null;
  readonly syncStep = signal<'idle' | 'consent' | 'preview' | 'done'>('idle');
  readonly syncReport = signal<ImportReport | null>(null);
  readonly importPreview = signal<{ debts: number; history: number; state: LocalState; savings: SavingsState | null } | null>(null);
  syncAgree = false;
  readonly connectionsView = signal<ConnectionsView | null>(null);
  readonly explanation = signal<Explanation | null>(null);
  newInstitution = '';
  eraseText = '';
  // Introdução em passos (app-v3 F.wizard)
  wiz = { step: 0, name: '', income: null as number | null, expenses: null as number | null, reserve: null as number | null, budget: null as number | null,
    debts: [] as Array<{ name: string; balance: number; minimum: number; rate: number | null; day: number }> };
  wizDebt = { name: '', balance: null as number | null, minimum: null as number | null, rate: null as number | null, day: 10 as number | null };
  readonly wizMessage = signal('');
  // Entrada fora da navegação principal: apresentação (onboarding) e login, conforme o design kit.
  readonly entry = signal<'intro' | 'auth' | null>(null);
  readonly introStep = signal(0);
  readonly INTRO = [
    { title: 'Organize', text: 'Junte suas dívidas em um só lugar, com saldo, parcela e vencimento de cada uma.', icon: 'debts' },
    { title: 'Planeje', text: 'Proteja o essencial e veja um plano possível: bola de neve ou avalanche, com os mesmos números.', icon: 'plan' },
    { title: 'Conquiste', text: 'Registre cada pagamento e acompanhe o caminho até a sua liberdade financeira.', icon: 'trophy' }
  ];
  readonly authTab = signal<'in' | 'up'>('in');
  authEmail = '';
  readonly authBusy = signal(false);
  readonly authError = signal('');
  // Paleta de comandos (Ctrl/⌘ + K)
  paletteQuery = '';
  readonly paletteIndex = signal(0);

  constructor() {
    this.local.applyAppearance(this.theme(), this.privacy());
    this.localScenarios.set(this.readLocalScenarios());
    const initial = this.screenFromHash();
    if (initial) this.page.set(initial);
    if (initial === 'accounts' && this.auth.authenticated()) this.loadConnections();
    window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); this.deferredInstall = e as unknown as { prompt(): Promise<unknown> }; this.canInstall.set(true); });
    // Plano para levar: os blocos recolhíveis (tabela do gráfico, "Como calculamos") vão abertos para o papel.
    let openedForPrint: HTMLDetailsElement[] = [];
    window.addEventListener('beforeprint', () => { const closed = [...document.querySelectorAll<HTMLDetailsElement>('details:not([open])')]; closed.forEach(d => d.open = true); openedForPrint.push(...closed); });
    window.addEventListener('afterprint', () => { openedForPrint.forEach(d => d.open = false); openedForPrint = []; });
    window.addEventListener('appinstalled', () => { this.deferredInstall = null; this.canInstall.set(false); });
    window.addEventListener('popstate', () => { this.closeDialog(); this.enterPage(this.screenFromHash() ?? 'home'); });
    window.addEventListener('keydown', e => {
      const t = e.target as HTMLElement | null;
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); this.openPalette(); return; }
      if (e.key.toLowerCase() === 'p' && !e.ctrlKey && !e.metaKey && !e.altKey && !(t && /INPUT|TEXTAREA|SELECT/.test(t.tagName))) this.togglePrivacy();
    });
    if (this.auth.authenticated()) { this.loadAccountDebts(); this.loadBudget(); this.loadPayments(); this.loadAdjustments(); this.loadAccountExtras(); this.sv.useAccount().then(() => { if (this.page() === 'save') this.enterSave(); }); }
    else this.syncLocalPayments();
    this.refresh();
    this.resetScenario();
    this.ensureNegDebt();
    document.title = `${PAGES[this.page()][0]} · Quita`;
    if (!this.accountMode() && !this.localState.onboarded) this.entry.set('intro');
  }

  // ───────── navegação ─────────
  private screenFromHash(): Screen | null { const id = window.location.hash.slice(1) as Screen; return PAGES[id] ? id : null; }
  go(id: Screen): void {
    this.closeDialog();
    if (window.location.hash.slice(1) !== id) history.pushState(null, '', '#' + id);
    this.enterPage(id);
    window.scrollTo?.({ top: 0 });
    setTimeout(() => { const h = document.querySelector<HTMLElement>('#view h1'); if (h) { h.tabIndex = -1; h.focus({ preventScroll: true }); } });
  }
  /** Efeitos de entrar numa tela, iguais pelo menu, pelo endereço ou pelos botões voltar/avançar. */
  private enterPage(id: Screen): void {
    if (id === 'lab') this.resetScenario();
    if (id === 'negotiate') this.ensureNegDebt();
    if (id === 'calendar') this.calOffset = 0;
    if (id === 'accounts' && this.auth.authenticated()) this.loadConnections();
    if (id === 'plan') this.explanation.set(null);
    if (id === 'save') this.enterSave();
    this.page.set(id);
    document.title = `${PAGES[id][0]} · Quita`;
  }
  tabCurrent(tab: 'home' | 'debts' | 'plan' | 'budget' | 'more'): boolean { return tab === 'more' ? !['home', 'debts', 'plan', 'budget'].includes(this.page()) : this.page() === tab; }
  crumb(): string { return `${this.displayName()}  /  ${PAGES[this.page()][0]}`; }
  displayName(): string { return this.accountMode() ? (this.auth.displayName() || 'Minha conta') : (this.profileName || 'Meu espaço'); }
  firstName(): string { return this.displayName().split(' ')[0]; }
  greeting(): string { const h = this.now.getHours(); return h < 5 ? 'Boa madrugada' : h < 12 ? 'Bom dia' : h < 18 ? 'Boa tarde' : 'Boa noite'; }
  dateLong(): string { const n = this.now; return `${['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'][n.getDay()]}, ${n.getDate()} de ${this.M().MONTHS_FULL[n.getMonth()]}`; }
  sessionExpired(): boolean { return this.accountMode() && !this.auth.authenticated(); }

  // ───────── diálogo e avisos ─────────
  openDialog(kind: Exclude<Dialog, null>): void {
    this.dialog.set(kind);
    setTimeout(() => { const el = this.dlgRef?.nativeElement; if (el && !el.open) el.showModal(); });
  }
  onDialogClose(): void { if (!this.dlgRef?.nativeElement.open) this.dialog.set(null); }
  closeDialog(): void { const el = this.dlgRef?.nativeElement; if (el?.open) el.close(); this.dialog.set(null); }
  dialogTitle(): string {
    switch (this.dialog()) {
      case 'debt': return this.form.id !== null ? 'Editar dívida' : 'Uma dívida de cada vez';
      case 'pay': return 'Mais um passo para a frente';
      case 'detail': return this.selected()?.name ?? 'Dívida';
      case 'tight': return 'Reorganizar um mês difícil';
      case 'fab': return 'O que você quer fazer?';
      case 'more': return 'Mais';
      case 'alerts': return 'Avisos';
      case 'palette': return 'Ir para';
      case 'confirm': return this.confirmBox()?.title ?? 'Confirmar';
      case 'adjust': return 'Ajustar saldo';
      case 'wizard': return ['Seu espaço para recomeçar', 'Primeiro, o seu mês', 'Suas dívidas', 'Seu primeiro plano'][this.wiz.step];
      default: return '';
    }
  }
  /** Confirmação no próprio diálogo do app (porte de U.confirm de ui.js), no lugar da caixa nativa do navegador. */
  ask(o: { title: string; text: string; label?: string; danger?: boolean; backup?: boolean }, run: () => void): void {
    this.confirmBox.set({ label: 'Confirmar', danger: false, backup: false, ...o, run });
    this.openDialog('confirm');
    setTimeout(() => (this.dlgRef?.nativeElement.querySelector<HTMLButtonElement>(o.danger ? '#confirm-no' : '#confirm-yes'))?.focus(), 30);
  }
  confirmYes(): void { const c = this.confirmBox(); this.closeDialog(); this.confirmBox.set(null); c?.run(); }
  toast(text: string): void {
    const id = Date.now() + Math.random();
    this.toasts.update(list => [...list.slice(-2), { id, text }]);
    setTimeout(() => this.toasts.update(list => list.filter(t => t.id !== id)), 4200);
  }

  // ───────── aparência e privacidade ─────────
  setTheme(theme: Theme): void { this.theme.set(theme); this.local.applyAppearance(theme, this.privacy()); this.persist(); }
  cycleTheme(): void { this.setTheme(this.theme() === 'auto' ? 'light' : this.theme() === 'light' ? 'dark' : 'auto'); }
  togglePrivacy(): void { this.privacy.set(!this.privacy()); this.local.applyAppearance(this.theme(), this.privacy()); this.persist(); this.toast(this.privacy() ? 'Modo discreto ligado.' : 'Modo discreto desligado.'); }
  saveProfile(): void { this.profileName = this.profileName.trim().slice(0, 60) || 'Meu espaço'; this.persist(); this.toast('Nome salvo.'); }

  // ───────── persistência local (quita-v3) ─────────
  private fromLocalDebts(state: LocalState): Debt[] {
    return state.debts.map(d => ({ id: d.id, name: d.name, balance: d.balance, rate: d.rate, minimum: d.minimum, essential: d.essential, dueDay: d.day, confirmedAt: d.confirmedAt }));
  }
  private persist(): void {
    const s = this.localState;
    s.theme = this.theme(); s.privacy = this.privacy(); s.name = this.profileName || s.name;
    if (!this.accountMode()) {
      s.demo = this.demo(); s.method = this.method(); s.unknownRate = Number(this.unknownRate) || 0; s.budget = Math.max(0, r2(Number(this.monthly) || 0));
      s.income = Math.max(0, r2(Number(this.income) || 0)); s.expenses = Math.max(0, r2(Number(this.expenses) || 0)); s.reserve = Math.max(0, r2(Number(this.reserve) || 0)); s.incomeDay = this.incomeDay;
      s.debts = this.debts().filter(d => typeof d.id === 'number' && !!d.dueDay).map(d => ({ id: d.id as number, name: d.name, balance: d.balance, rate: d.rate, minimum: d.minimum, day: d.dueDay!, essential: d.essential, confirmedAt: d.confirmedAt ?? null }));
    }
    if (!this.local.save(s) && !this.accountMode()) this.toast('O navegador não conseguiu salvar. Exporte seus dados antes de sair.');
  }
  private syncLocalPayments(): void {
    this.payments.set([...this.localState.history].filter(h => h.kind === 'payment').reverse().map(h => ({
      id: 'local-' + h.paymentId, debtId: String(h.debtId), amountCents: Math.round(h.amount * 100), paidOn: h.iso ?? this.todayIso,
      source: 'MANUAL' as const, status: 'RECORDED' as const, idempotencyKey: '', reversedPaymentId: null, createdAt: h.iso ?? ''
    })));
  }
  private reloadFromLocal(state: LocalState): void {
    this.localState = state;
    this.demo.set(state.demo); this.method.set(state.method); this.theme.set(state.theme); this.privacy.set(state.privacy);
    this.profileName = state.name; this.unknownRate = state.unknownRate; this.monthly = state.budget;
    this.income = state.income; this.expenses = state.expenses; this.reserve = state.reserve; this.incomeDay = state.incomeDay;
    this.debts.set(this.fromLocalDebts(state)); this.localScenarios.set(this.readLocalScenarios());
    this.local.applyAppearance(state.theme, state.privacy);
    this.syncLocalPayments(); this.refresh(); this.resetScenario(); this.ensureNegDebt();
  }

  // ───────── derivação (mesmas regras do app-v3) ─────────
  private get E() { return this.api.E; }
  M() { return this.api.model; }
  engineDebts(): EngineDebt[] { return this.api.toEngine(this.debts()); }
  activeDebts(): Debt[] { return this.debts().filter(d => d.balance > 0.005); }
  debtByEngineId(id: number): Debt | undefined { return this.debts()[id - 1]; }
  engineId(debt: Debt): number { return this.debts().indexOf(debt) + 1; }
  modelState(): ModelState {
    const debts = this.debts();
    const history = this.accountMode()
      ? this.payments().filter(p => p.source === 'MANUAL' && p.status === 'RECORDED').map(p => ({ debtId: debts.findIndex(d => String(d.id) === p.debtId) + 1 || null, kind: 'payment' as const, iso: p.paidOn, amount: p.amountCents / 100 }))
      : this.localState.history.filter(h => h.iso).map(h => ({ debtId: debts.findIndex(d => d.id === h.debtId) + 1 || null, kind: h.kind, iso: h.iso!, amount: h.amount }));
    return {
      demo: this.demo() && !this.accountMode(), income: Number(this.income) || 0, expenses: Number(this.expenses) || 0, reserve: Number(this.reserve) || 0,
      budget: Number(this.monthly) || 0, incomeDay: this.incomeDay, debts: this.engineDebts().map(d => ({ ...d, day: d.day ?? NaN })), history
    };
  }
  refresh(): void {
    try {
      const s = this.modelState(), M = this.M(), E = this.E, budget = s.budget;
      const sim = E.simulate(s.debts, budget, this.method(), {});
      const other = E.simulate(s.debts, budget, this.method() === 'snow' ? 'avalanche' : 'snow', {});
      const active = s.debts.filter(x => x.balance > 0.005), dated = { ...s, debts: s.debts.filter(x => Number.isFinite(x.day!)) };
      const paid = this.accountMode() ? this.payments().filter(p => p.source === 'MANUAL' && p.status === 'RECORDED').reduce((a, p) => a + p.amountCents / 100, 0) : this.localState.paid;
      this.d.set({
        total: r2(active.reduce((a, x) => a + x.balance, 0)), mins: r2(active.reduce((a, x) => a + x.minimum, 0)),
        avail: Math.max(0, r2(s.income - s.expenses - s.reserve)), margin: r2(s.income - s.expenses - s.reserve - budget), paid: r2(paid),
        unknown: active.filter(x => !E.known(x)).length, sim, snow: this.method() === 'snow' ? sim : other, aval: this.method() === 'avalanche' ? sim : other,
        conf: M.confidence(s), alerts: M.alerts(dated)
      });
      this.error.set('');
      this.applyPhase();
    } catch {
      this.error.set('Não foi possível calcular. Verifique se o motor local está carregado.');
    }
  }
  D(): Derived { return this.d()!; }

  // ───────── fase da jornada e cores ─────────
  /** No aperto: parcelas ou essencial passam da renda, ou menos de 25% pago. Venceu: nenhuma dívida em aberto depois de ter tido alguma. */
  phase(): Phase {
    const d = this.d(); if (!d) return 'saindo';
    if (!this.activeDebts().length) return this.debts().length || d.paid > 0 ? 'venceu' : 'saindo';
    if (d.alerts.some(a => a.level === 'danger') || this.progress() < 25) return 'aperto';
    return 'saindo';
  }
  phaseText(): string {
    const p = this.phase(), pr = num(Math.min(100, this.d() ? this.progress() : 0), 0);
    return p === 'aperto' ? `${pr}% do caminho pago. O foco agora é respirar: proteger o essencial e pagar uma dívida por vez.`
      : p === 'saindo' ? `${pr}% do caminho já ficou para trás. Mantenha o ritmo e comece a reserva.`
      : 'Nenhuma dívida em aberto. Agora o dinheiro que ia para parcelas pode trabalhar para você.';
  }
  private readPhasePref(): boolean { try { return window.localStorage.getItem(PHASE_KEY) !== 'off'; } catch { return true; } }
  setPhaseColors(on: boolean): void {
    this.phaseColors.set(on);
    try { window.localStorage.setItem(PHASE_KEY, on ? 'on' : 'off'); } catch { /* preferência só desta sessão */ }
    this.applyPhase(); this.toast(on ? 'As cores acompanham a sua fase.' : 'Cores fixas no verde do Quita.');
  }
  private applyPhase(): void {
    const root = document.documentElement, p = this.phaseColors() ? this.phase() : 'saindo';
    if (root.dataset['phase'] !== p) { root.dataset['phase'] = p; this.local.applyAppearance(this.theme(), this.privacy()); }
  }

  // ───────── guardar e investir ─────────
  goals(): SavingsGoal[] { return this.sv.state().goals; }
  goalSaved(g: SavingsGoal): number { return this.sv.saved(g.id); }
  goalPct(g: SavingsGoal): number { return g.target > 0 ? Math.min(100, this.goalSaved(g) / g.target * 100) : 0; }
  goalKindLabel(k: GoalKind): string { return k === 'reserva' ? 'Reserva de emergência' : k === 'investimento' ? 'Investimento' : 'Objetivo'; }
  goalName(id: SavingsId): string { return this.goals().find(g => String(g.id) === String(id))?.name ?? 'Caixinha'; }
  recentMoves(): SavingsMove[] { return [...this.sv.state().moves].sort((a, b) => b.iso.localeCompare(a.iso) || String(b.id).localeCompare(String(a.id))).slice(0, 12); }
  /** Reserva sugerida: de 3 a 6 meses do essencial informado no orçamento. */
  reserveRange(): { min: number; max: number } { const e = Number(this.expenses) || 0; return { min: r2(e * 3), max: r2(e * 6) }; }
  hasReserve(): boolean { return this.goals().some(g => g.kind === 'reserva'); }
  /** Maior taxa mensal informada entre as dívidas em aberto (null se nenhuma tem taxa). */
  topDebtRate(): number | null { const r = this.activeDebts().map(d => d.rate).filter((x): x is number => x !== null && Number.isFinite(x)); return r.length ? Math.max(...r) : null; }
  async addGoal(): Promise<void> {
    const name = this.goalForm.name.trim(), target = Number(this.goalForm.target) || 0;
    if (!name) { this.saveMessage.set('Dê um nome para a caixinha.'); return; }
    if (target < 0 || target > 1e10) { this.saveMessage.set('A meta precisa ser um valor positivo.'); return; }
    if (this.svBusy()) return;
    this.svBusy.set(true);
    const g = await this.sv.addGoal(name, this.goalForm.kind, target);
    this.svBusy.set(false);
    if (typeof g === 'string') { this.saveMessage.set(g); return; }
    this.goalForm = { name: '', kind: 'objetivo', target: null }; this.moveForm.goalId = String(g.id); this.saveMessage.set('');
    this.toast(`Caixinha "${g.name}" criada.`);
  }
  async createReserve(): Promise<void> {
    if (this.svBusy()) return;
    this.svBusy.set(true);
    const g = await this.sv.addGoal('Reserva de emergência', 'reserva', this.reserveRange().min || 1000);
    this.svBusy.set(false);
    if (typeof g === 'string') { this.toast(g); return; }
    this.moveForm.goalId = String(g.id); this.toast('Reserva de emergência criada com meta de 3 meses do essencial.');
  }
  async registerMove(): Promise<void> {
    const g = this.goals().find(x => String(x.id) === this.moveForm.goalId), amount = Number(this.moveForm.amount) || 0, dir = this.moveForm.dir;
    if (!g) { this.saveMessage.set('Escolha a caixinha.'); return; }
    if (!(amount > 0) || amount > 1e10) { this.saveMessage.set('Informe um valor maior que zero.'); return; }
    if (!/^\d{4}-\d{2}-\d{2}$/.test(this.moveForm.date)) { this.saveMessage.set('Informe a data.'); return; }
    if (dir === 'out' && amount > this.goalSaved(g) + 0.005) { this.saveMessage.set(`Em "${g.name}" há ${money(this.goalSaved(g))} guardados. Não dá para retirar mais que isso.`); return; }
    if (this.svBusy()) return;
    // A mesma chave é reaproveitada se a pessoa tentar de novo com os mesmos dados (ex.: falha de rede): a conta não grava duas vezes.
    const sig = `${g.id}|${dir}|${amount}|${this.moveForm.date}`;
    if (this.moveKey.sig !== sig) this.moveKey = { sig, key: crypto.randomUUID() };
    this.svBusy.set(true);
    const err = await this.sv.move(g.id, dir === 'in' ? amount : -amount, this.moveForm.date, this.moveKey.key);
    this.svBusy.set(false);
    if (err) { this.saveMessage.set(err); return; }
    this.moveKey = { sig: '', key: '' };
    this.saveMessage.set(''); this.moveForm.amount = null; this.simForm.start = this.sv.total();
    this.toast(dir === 'in' ? `${money(amount)} guardados em "${g.name}".` : `${money(amount)} retirados de "${g.name}".`);
    if (dir === 'in' && g.target > 0 && this.goalSaved(g) >= g.target && this.goalSaved(g) - amount < g.target) this.toast(`Meta de "${g.name}" alcançada!`);
  }
  async undoMove(m: SavingsMove): Promise<void> {
    const err = await this.sv.undoMove(m.id);
    if (err) { this.toast(err); return; }
    this.simForm.start = this.sv.total(); this.toast('Movimento desfeito.');
  }
  removeGoal(g: SavingsGoal, confirmed = false): void {
    if (!confirmed) return this.ask({ title: `Excluir "${g.name}"?`, text: 'A caixinha e os movimentos dela saem do app. Isto não mexe no dinheiro de verdade, que continua onde você guardou.', label: 'Excluir caixinha', danger: true }, () => this.removeGoal(g, true));
    this.sv.removeGoal(g.id).then(err => {
      if (err) { this.toast(err); return; }
      this.simForm.start = this.sv.total(); if (this.moveForm.goalId === String(g.id)) this.moveForm.goalId = ''; this.toast('Caixinha excluída.');
    });
  }
  /** Simulação do quanto rende: começa no que já está guardado, a não ser que a pessoa mude. */
  enterSave(): void { this.simForm = { ...this.sv.state().plan, start: this.sv.total() }; if (!this.moveForm.goalId && this.goals().length) this.moveForm.goalId = String(this.goals()[0].id); }
  simPoints(): number[] {
    const f = this.simForm, months = Math.min(600, Math.max(1, Math.round(Number(f.months) || 1)));
    return project(Math.max(0, Number(f.start) || 0), Math.max(0, Number(f.monthly) || 0), Math.min(20, Math.max(0, Number(f.rate) || 0)), months);
  }
  simResult(): { final: number; invested: number; earned: number; months: number } {
    const pts = this.simPoints(), months = pts.length - 1, invested = r2((Number(this.simForm.start) || 0) + (Number(this.simForm.monthly) || 0) * months), final = pts[months];
    return { final, invested, earned: r2(final - invested), months };
  }
  savingsChart(): Chart {
    const pts = this.simPoints(), f = this.simForm, base = pts.map((_, i) => r2((Number(f.start) || 0) + (Number(f.monthly) || 0) * i));
    return this.lineChart([{ name: 'Com rendimento', points: pts, color: 'var(--chart-1)' }, { name: 'Só o que você guardou', points: base, color: 'var(--chart-2)', dash: true }], 'Quanto o dinheiro guardado pode render');
  }
  async saveSimPlan(): Promise<void> { const err = await this.sv.setPlan({ monthly: Number(this.simForm.monthly) || 0, rate: Number(this.simForm.rate) || 0, months: Number(this.simForm.months) || 24 }); this.toast(err ?? (this.accountMode() ? 'Plano de guardar salvo na conta.' : 'Plano de guardar salvo.')); }
  /** Venceu: o valor que ia para as parcelas vira aporte mensal. */
  useDebtBudgetForSaving(): void { this.simForm.monthly = Number(this.monthly) || 0; this.saveSimPlan(); }

  // ───────── Hoje ─────────
  topAlerts(): ModelAlert[] { return this.D().alerts.filter(a => !a.id.startsWith('due-')); }
  attentionCount(): number { return this.d() ? this.D().alerts.filter(a => a.level !== 'info').length : 0; }
  prio(): EngineDebt | null { return this.E.order(this.engineDebts(), this.method())[0] ?? null; }
  prioDebt(): Debt | null { const p = this.prio(); return p ? this.debtByEngineId(p.id) ?? null : null; }
  prioPay(): number { const p = this.prio(); if (!p) return 0; return (this.D().sim.firstMonth?.payments.find(x => x.id === p.id) ?? { amount: p.minimum }).amount; }
  progress(): number { const d = this.D(); return d.paid / Math.max(d.total + d.paid, 1) * 100; }
  ringDash(p: number, r = 46): string { const c = 2 * Math.PI * r, v = Math.max(0, Math.min(100, p)); return `${Math.max(v > 0 ? 3 : 0, c * v / 100)} ${c}`; }
  /** Mês em que cai o pagamento número `months` do plano. O mês 1 é o mês atual (o mesmo de "O que pagar este mês"). */
  endLabel(months: number): string { return this.M().endLabel(Math.max(0, months - 1), this.now); }
  whyText(): string {
    const p = this.prio(); if (!p) return '';
    return (p.essential ? 'Você marcou esta dívida como risco ao essencial. Essa marcação vem de você e vence a ordem por saldo ou por juros.'
      : this.method() === 'snow' ? 'Na bola de neve o menor saldo vem primeiro. Quando ele acaba, a parcela liberada passa para a próxima dívida.'
      : 'Na avalanche a maior taxa mensal vem primeiro, para reduzir o custo dos juros. A parcela liberada passa para a próxima.') + ' A projeção considera as taxas informadas e não inclui multas, seguros nem novos gastos.';
  }
  checklistRows(): Array<{ debt: Debt; amount: number; days: number; paid: boolean; focus: boolean }> {
    const fm = this.D().sim.firstMonth?.payments ?? [], s = this.modelState(), prio = this.prio();
    return fm.map(p => {
      const debt = this.debtByEngineId(p.id); if (!debt || debt.balance <= 0.005) return null;
      const days = debt.dueDay ? this.M().nextDue(debt.dueDay, this.now).days : 99;
      const paid = p.amount > 0 && this.M().paidThisMonth(s, p.id, this.now) >= Math.min(p.amount, debt.balance) - 0.005;
      return { debt, amount: p.amount, days, paid, focus: prio?.id === p.id };
    }).filter((x): x is NonNullable<typeof x> => !!x).sort((a, b) => a.days - b.days);
  }
  checklistTotal(): number { return this.checklistRows().reduce((a, x) => a + x.amount, 0); }
  checklistPaid(): number { return this.checklistRows().filter(x => x.paid).length; }
  dueText(days: number): string { return days === 0 ? 'hoje' : days === 1 ? 'amanhã' : days === 99 ? 'sem vencimento' : 'em ' + days + ' dias'; }
  budgetSplit(): { essential: number; reserve: number; plan: number } {
    const inc = Number(this.income) || 0, e = Number(this.expenses) || 0, r = Number(this.reserve) || 0, b = Number(this.monthly) || 0, sum = Math.max(inc, e + r + b, 1);
    return { essential: e / sum * 100, reserve: r / sum * 100, plan: b / sum * 100 };
  }
  milestones(): Array<{ icon: string; title: string; text: string; reached: boolean }> {
    const d = this.D(), quitadas = this.debts().filter(x => x.balance <= 0.005).length, pays = this.payments().filter(p => p.source === 'MANUAL').length, prog = this.progress();
    return [
      { icon: 'flag', title: 'Primeiro pagamento', text: 'Registrado por você', reached: pays >= 1 },
      { icon: 'check', title: 'Primeira dívida quitada', text: quitadas ? `${quitadas} quitada${quitadas > 1 ? 's' : ''}` : 'Ainda por vir', reached: quitadas >= 1 },
      { icon: 'trend', title: 'Um quarto do caminho', text: `${num(Math.min(prog, 100), 0)}% já pago`, reached: prog >= 25 },
      { icon: 'spark', title: 'Metade do caminho', text: 'Metade do saldo inicial', reached: prog >= 50 },
      { icon: 'heart', title: 'Zerar as dívidas', text: 'Espaço para o que vem depois', reached: d.total <= 0.005 && this.debts().length > 0 }
    ];
  }
  alertAction(a: ModelAlert): void {
    const act = a.action; if (!act) return;
    const debt = act.id ? this.debtByEngineId(act.id) : undefined;
    if (act.go) this.go((PAGES as Record<string, unknown>)[act.go] ? act.go as Screen : 'home');
    else if (act.act === 'tight') this.openDialog('tight');
    else if (act.act === 'pay' && debt) this.openPay(debt);
    else if (act.act === 'detail' && debt) this.openDetail(debt);
  }
  tight() { return this.E.allocateTight(this.engineDebts(), this.D().avail); }

  // ───────── gráficos (porte de ui.js: lineChart e compChart) ─────────
  lineChart(series: Series[], label = 'Projeção do saldo ao longo dos meses', noArea = false): Chart {
    const W = this.narrow ? 420 : 640, H = this.narrow ? 260 : 240, L = 56, R = 16, T = 14, B = 30;
    const n = Math.max(1, ...series.map(s => s.points.length - 1));
    const max = niceMax(Math.max(1, ...series.flatMap(s => s.points)));
    const x = (i: number) => L + (i / n) * (W - L - R), y = (v: number) => T + (1 - v / max) * (H - T - B);
    const grid = [0, 1, 2, 3, 4].map(i => { const v = max * (1 - i / 4); return { y: y(v), label: short(v) }; });
    const xt = (this.narrow ? [0, .5, 1] : [0, .25, .5, .75, 1]).map(f => Math.round(n * f)).filter((v, i, a) => a.indexOf(v) === i)
      .map(i => ({ x: x(i), label: i === 0 ? 'Hoje' : this.endLabel(i), anchor: i === 0 ? 'start' : i === n ? 'end' : 'middle' }));
    const id = 'c' + label.replace(/\W/g, '').slice(0, 24) + series.length;
    const paths = series.map((s, k) => {
      const d = s.points.map((v, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(' ');
      return { d, area: k === 0 && !noArea ? `${d} L${x(s.points.length - 1).toFixed(1)},${y(0)} L${x(0)},${y(0)} Z` : null, color: s.color, width: k ? 2.2 : 3, dash: !!s.dash };
    });
    const rows = [...new Set([0, 1, 2, 3, 6, 9, 12, 18, 24, 36, 48, 60, n].filter(i => i <= n))].sort((a, b) => a - b)
      .map(i => ({ label: i === 0 ? 'Hoje' : this.endLabel(i), values: series.map(s => s.points[i]) }));
    return { id, label, W, H, L, R, T, B, n, max, grid, xt, paths, series, rows };
  }
  chartX(c: Chart, i: number): number { return c.L + (i / c.n) * (c.W - c.L - c.R); }
  chartY(c: Chart, v: number): number { return c.T + (1 - v / c.max) * (c.H - c.T - c.B); }
  cursor(c: Chart): number | null { const v = this.chartCursor()[c.id]; return v === undefined ? null : v; }
  setCursor(c: Chart, i: number | null): void { this.chartCursor.update(m => { const next = { ...m }; if (i === null) delete next[c.id]; else next[c.id] = Math.max(0, Math.min(c.n, i)); return next; }); }
  chartKey(e: KeyboardEvent, c: Chart): void {
    const cur = this.cursor(c) ?? 0, step = e.shiftKey ? 12 : 1;
    const next = e.key === 'ArrowRight' ? cur + step : e.key === 'ArrowLeft' ? cur - step : e.key === 'Home' ? 0 : e.key === 'End' ? c.n : e.key === 'Escape' ? null : undefined;
    if (next === undefined) return; e.preventDefault(); this.setCursor(c, next);
  }
  chartMove(e: PointerEvent, c: Chart): void {
    const svg = (e.currentTarget as HTMLElement).querySelector('svg'); if (!svg) return;
    const box = svg.getBoundingClientRect(), px = (e.clientX - box.left) / box.width * c.W;
    this.setCursor(c, Math.round((px - c.L) / (c.W - c.L - c.R) * c.n));
  }
  tipLeft(c: Chart, i: number): string { return `min(calc(${(this.chartX(c, i) / c.W * 100).toFixed(1)}% + 12px), calc(100% - 170px))`; }
  chartTipLabel(i: number): string { return i === 0 ? 'Hoje' : `${this.endLabel(i)} · mês ${i}`; }
  compBars(schedule: LocalEngineResult['schedule'], limit = 24) {
    const rows = schedule.slice(0, limit); if (!rows.length) return null;
    const W = this.narrow ? 420 : 640, H = this.narrow ? 240 : 230, L = 56, R = 8, T = 10, B = 28;
    const max = niceMax(Math.max(1, ...rows.map(r => r.paid))), bw = (W - L - R) / rows.length, y = (v: number) => T + (1 - v / max) * (H - T - B);
    const bars = rows.map((r, i) => {
      const x = L + i * bw + bw * .14, w = bw * .72, hp = y(0) - y(r.principalPortion), hi = y(0) - y(r.interestPortion);
      return { title: `${this.endLabel(r.month)}: ${money(r.paid)} (principal ${money(r.principalPortion)}, juros ${money(r.interestPortion)})`, x, w, py: y(0) - hp, ph: Math.max(0, hp), iy: y(0) - hp - hi, ih: Math.max(0, hi) };
    });
    const grid = [0, 1, 2, 3].map(i => { const v = max * (1 - i / 3); return { y: y(v), label: short(v) }; });
    return { W, H, L, R, bars, grid, first: this.endLabel(1), last: this.endLabel(rows[rows.length - 1].month), count: rows.length };
  }

  // ───────── Dívidas ─────────
  /** Situação de uma dívida no mês: quitada, atrasada (vencimento deste mês passou sem pagamento registrado que cubra a parcela) ou em dia. */
  debtStatus(d: Debt): 'paid' | 'late' | 'ok' {
    if (d.balance <= 0.005) return 'paid';
    if (!d.dueDay) return 'ok';
    const n = this.now, dim = new Date(n.getFullYear(), n.getMonth() + 1, 0).getDate(), due = Math.min(d.dueDay, dim);
    if (n.getDate() <= due) return 'ok';
    const need = Math.min(d.minimum, d.balance);
    return need > 0.005 && this.M().paidThisMonth(this.modelState(), this.engineId(d), n) < need - 0.005 ? 'late' : 'ok';
  }
  debtMatches(d: Debt, f: DebtFilter): boolean {
    return f === 'all' || (f === 'paid' ? d.balance <= 0.005 : f === 'unconfirmed' ? d.balance > 0.005 && !d.confirmedAt : this.debtStatus(d) === f);
  }
  readonly DEBT_FILTERS: Array<[DebtFilter, string]> = [['all', 'Todas'], ['ok', 'Em dia'], ['late', 'Atrasadas'], ['paid', 'Quitadas'], ['unconfirmed', 'Sem confirmação']];
  debtCount(f: DebtFilter): number { return this.debts().filter(x => this.debtMatches(x, f)).length; }
  filteredDebts(): Debt[] { const f = this.debtFilter(); return this.debts().filter(x => this.debtMatches(x, f)).sort((a, b) => Number(a.balance <= 0.005) - Number(b.balance <= 0.005)); }
  /** Pagamentos registrados para a dívida. No modo local eles já reduziram o saldo, então a base (saldo + pago) é conhecida. */
  debtPaid(d: Debt): number {
    if (this.accountMode()) return this.payments().filter(p => p.debtId === String(d.id) && p.source === 'MANUAL' && p.status === 'RECORDED').reduce((a, p) => a + p.amountCents / 100, 0);
    return this.localState.history.filter(h => h.debtId === d.id && h.kind === 'payment').reduce((a, h) => a + h.amount, 0);
  }
  debtPct(d: Debt): number | null { const p = this.debtPaid(d); if (this.accountMode() || p <= 0) return d.balance <= 0.005 ? 100 : null; return Math.min(100, p / (p + d.balance) * 100); }
  monthBars(): Array<{ key: string; label: string; value: number; color: string; h: number }> {
    const rows = [['inc', 'Renda', Number(this.income) || 0, 'var(--k-primary)'], ['exp', 'Despesas', Number(this.expenses) || 0, 'var(--k-error)'], ['plan', 'Dívidas', Number(this.monthly) || 0, 'var(--k-gold)'], ['res', 'Reserva', Number(this.reserve) || 0, 'var(--k-info)']] as const;
    const max = Math.max(...rows.map(r => r[2]), 1);
    return rows.map(r => ({ key: r[0], label: r[1], value: r[2], color: r[3], h: Math.max(r[2] > 0 ? 4 : 0, r[2] / max * 100) }));
  }
  budgetRows(): Array<{ label: string; icon: string; value: number; pct: number; color: string }> {
    const inc = Number(this.income) || 0, pctOf = (v: number) => inc > 0 ? v / inc * 100 : 0;
    return [
      { label: 'Essenciais', icon: 'home2', value: Number(this.expenses) || 0, pct: pctOf(Number(this.expenses) || 0), color: 'var(--k-primary)' },
      { label: 'Reserva', icon: 'piggy', value: Number(this.reserve) || 0, pct: pctOf(Number(this.reserve) || 0), color: 'var(--k-info)' },
      { label: 'Dívidas (plano)', icon: 'card', value: Number(this.monthly) || 0, pct: pctOf(Number(this.monthly) || 0), color: 'var(--k-gold)' }
    ];
  }
  monthTitle(): string { return this.M().MONTHS_FULL[this.now.getMonth()] + ' de ' + this.now.getFullYear(); }
  reserveGoal(): SavingsGoal | null { return this.goals().find(g => g.kind === 'reserva') ?? null; }
  goalIcon(g: SavingsGoal): string { const n = g.name.toLowerCase(); return g.kind === 'reserva' ? 'shield' : g.kind === 'investimento' ? 'trend' : /viag|férias|ferias/.test(n) ? 'plane' : /carro|moto/.test(n) ? 'car' : /casa|apart|moradia/.test(n) ? 'home2' : /curso|estud|facul/.test(n) ? 'school' : 'piggy'; }
  /** Meses até a meta com o aporte planejado e a taxa informada (aporte no fim do mês). null se não alcança em 600 meses. */
  goalEta(g: SavingsGoal): number | null {
    let v = this.goalSaved(g); const t = g.target, a = Number(this.sv.state().plan.monthly) || 0, r = (Number(this.sv.state().plan.rate) || 0) / 100;
    if (!(t > 0)) return null; if (v >= t) return 0;
    for (let m = 1; m <= 600; m++) { v = v * (1 + r) + a; if (v >= t) return m; }
    return null;
  }
  registerFor(g: SavingsGoal): void { this.moveForm.goalId = String(g.id); this.moveForm.dir = 'in'; setTimeout(() => { const el = document.querySelector<HTMLInputElement>('input[name=moveAmount]'); el?.scrollIntoView({ block: 'center' }); el?.focus(); }); }
  focusField(name: string): void { setTimeout(() => { const el = document.querySelector<HTMLElement>(`[name=${name}], #${name}`); el?.scrollIntoView({ block: 'center' }); el?.focus(); }); }
  firstPlanDebt(): { d: EngineDebt; pay: number } | null { const p = this.prio(); return p ? { d: p, pay: this.prioPay() } : null; }
  initials(name: string): string { return name.trim().split(/\s+/).slice(0, 2).map(w => w[0] || '').join('').toUpperCase(); }
  rateText(d: Debt): string { return d.rate !== null ? pct(d.rate) + ' ao mês' : 'não informada'; }
  daysSince(d: Debt): number | null { return this.M().daysSince(d.confirmedAt ?? null, this.now); }
  nextDueDays(d: Debt): number | null { return d.dueDay ? this.M().nextDue(d.dueDay, this.now).days : null; }
  payoffText(d: Debt): string {
    if (d.balance <= 0.005) return 'sem saldo';
    const ev = this.D().sim.events.find(e => e.id === this.engineId(d));
    return ev ? 'quitação prevista em ' + (ev.month ? this.endLabel(ev.month) : 'agora') : 'sem previsão';
  }
  historyRows(): Array<{ key: string; name: string; date: string; kind: 'payment' | 'adjustment' | 'reversal'; amount: number; undoable: boolean; reversed: boolean; note?: string; payment?: PaymentRecord; adjustment?: BalanceAdjustmentRecord }> {
    if (this.accountMode()) {
      const pays = this.payments().map(p => ({ at: p.createdAt, row: { key: p.id, name: this.paymentDebtName(p.debtId), date: this.formatDate(p.paidOn), kind: p.source === 'REVERSAL' ? 'reversal' as const : 'payment' as const, amount: p.amountCents / 100, undoable: p.source === 'MANUAL' && p.status === 'RECORDED', reversed: p.status === 'REVERSED' && p.source !== 'REVERSAL', payment: p } }));
      const adjs = this.balanceAdjustments().map(a => ({ at: a.createdAt, row: { key: 'adj-' + a.id, name: this.paymentDebtName(a.debtId), date: this.formatDate(a.adjustedOn), kind: 'adjustment' as const, amount: a.deltaCents / 100, undoable: a.source === 'MANUAL' && a.status === 'RECORDED', reversed: a.status === 'REVERSED', note: a.source === 'REVERSAL' ? 'ajuste desfeito (o saldo voltou)' : a.status === 'REVERSED' ? 'ajuste de saldo, desfeito' : undefined, adjustment: a } }));
      return [...pays, ...adjs].sort((x, y) => y.at.localeCompare(x.at)).map(x => x.row);
    }
    return this.localState.history.slice().reverse().slice(0, 40).map(h => ({ key: 'local-' + h.paymentId, name: h.name, date: h.date, kind: h.kind, amount: h.amount, undoable: true, reversed: false }));
  }
  paymentDebtName(debtId: string): string { return this.debts().find(d => String(d.id) === debtId)?.name ?? 'Dívida arquivada ou removida'; }
  formatDate(iso: string): string { const [y, m, d] = iso.split('-'); return `${d}/${m}/${y}`; }

  openNewDebt(): void {
    this.form = { id: null, name: '', balance: null, minimum: null, rate: null, unknown: false, day: 10, essential: false };
    this.calc = { pv: null, pmt: null, n: null }; this.formMessage.set('');
    this.openDialog('debt');
  }
  openEdit(d: Debt): void {
    this.form = { id: d.id, name: d.name, balance: d.balance, minimum: d.minimum, rate: d.rate, unknown: d.rate === null, day: d.dueDay ?? null, essential: d.essential };
    this.calc = { pv: null, pmt: null, n: null }; this.formMessage.set('');
    this.openDialog('debt');
  }
  openDetail(d: Debt): void { this.selected.set(d); this.openDialog('detail'); }
  detailInfo(d: Debt) {
    const g = this.E.diagnose([this.api.toEngine([d])[0]])[0];
    const ev = this.D().sim.events.find(e => e.id === this.engineId(d));
    return { g, ev, done: d.balance <= 0.005, mine: this.historyRows().filter(h => h.name === d.name).slice(0, 5) };
  }
  calcRate(): void {
    const { pv, pmt, n } = this.calc;
    const rate = pv && pmt && n ? this.E.impliedRate(Number(pv), Number(pmt), Math.round(Number(n))) : null;
    if (rate === null) { this.formMessage.set('Não foi possível calcular com esses valores. Confira à vista, parcela e número de parcelas.'); return; }
    this.form.rate = rate; this.form.unknown = false; this.formMessage.set(`Taxa estimada de ${pct(rate)} ao mês preenchida.`);
  }
  saveDebt(): void {
    const f = this.form, name = f.name.trim(), balance = Number(f.balance), minimum = Number(f.minimum), day = Number(f.day);
    this.formMessage.set('');
    if (!name || f.balance === null || f.minimum === null || !Number.isFinite(balance) || !Number.isFinite(minimum) || balance < 0 || minimum < 0) { this.formMessage.set('Informe nome, saldo e parcela com valores iguais ou maiores que zero.'); return; }
    const rate = f.unknown ? null : (f.rate === null ? null : Number(f.rate));
    if (!f.unknown && (rate === null || !Number.isFinite(rate) || rate < 0 || rate > 100)) { this.formMessage.set('Informe a taxa entre 0 e 100% ao mês ou marque "Não sei a taxa".'); return; }
    if (!Number.isInteger(day) || day < 1 || day > 31) { this.formMessage.set('O dia do vencimento precisa estar entre 1 e 31.'); return; }
    if (this.sessionExpired()) { this.formMessage.set('Sua sessão expirou. Entre novamente para salvar.'); return; }
    if (this.accountMode()) {
      const body = { creditor: name, name, balanceCents: Math.round(balance * 100), monthlyRate: rate, minimumCents: Math.round(minimum * 100), dueDay: day, essentialRisk: f.essential };
      const current = this.debts().find(d => d.id === f.id);
      const request = typeof f.id === 'string' && current?.version ? this.debtApi.update(f.id, current.version, body) : this.debtApi.create(body);
      this.saving.set(true);
      request.subscribe({
        next: saved => { this.debts.update(items => items.some(i => i.id === saved.id) ? items.map(i => i.id === saved.id ? saved : i) : [...items, saved]); this.saving.set(false); this.closeDialog(); this.refresh(); this.toast(f.id ? 'Alterações salvas na conta.' : 'Dívida cadastrada na conta.'); },
        error: (e: { status?: number }) => { this.saving.set(false); this.formMessage.set(e.status === 412 ? 'Esta dívida mudou em outra sessão. Feche, recarregue e tente de novo.' : 'Não foi possível salvar. Confira sua sessão e tente novamente.'); }
      });
      return;
    }
    const values = { name, balance: r2(balance), rate, minimum: r2(minimum), essential: f.essential, dueDay: day };
    if (f.id !== null) {
      const old = this.debts().find(d => d.id === f.id), changed = !!old && Math.abs(old.balance - values.balance) > 0.004;
      if (old && changed) this.localState.history.push({ paymentId: Date.now(), debtId: old.id as number, name, amount: r2(values.balance - old.balance), date: this.todayIso.split('-').reverse().join('/'), iso: this.todayIso, kind: 'adjustment' });
      this.debts.update(items => items.map(i => i.id === f.id ? { ...i, ...values, confirmedAt: changed ? this.todayIso : i.confirmedAt } : i));
      this.toast(changed ? 'Saldo ajustado. Ajuste não é pagamento.' : 'Alterações salvas.');
    } else {
      const id = Math.max(0, ...this.debts().map(d => typeof d.id === 'number' ? d.id : 0)) + 1;
      this.debts.update(items => [...items, { id, ...values, confirmedAt: null }]);
      this.toast('Dívida cadastrada. Seu plano foi atualizado.');
    }
    this.persist(); this.refresh(); this.closeDialog();
  }
  /** Ajuste de saldo (porte de F.adjustModal): corrige o saldo informado pelo credor. Não é pagamento. */
  openAdjust(d: Debt): void { this.selected.set(d); this.adjustValue = d.balance; this.adjustMessage.set(''); this.adjustKey = 'ajuste-' + crypto.randomUUID(); this.openDialog('adjust'); }
  saveAdjust(): void {
    const d = this.selected(), nb = Number(this.adjustValue);
    if (!d) return;
    if (this.adjustValue === null || !Number.isFinite(nb) || nb < 0) { this.adjustMessage.set('Informe um saldo válido, igual ou maior que zero.'); return; }
    if (this.sessionExpired()) { this.adjustMessage.set('Sua sessão expirou. Entre novamente para salvar.'); return; }
    const balance = r2(nb), diff = r2(balance - d.balance);
    if (this.accountMode()) {
      if (typeof d.id !== 'string' || !d.version) return;
      // Saldo igual: só registra que o usuário conferiu hoje.
      if (Math.abs(diff) <= 0.004) { this.closeDialog(); this.confirmBalance(d); return; }
      this.saving.set(true);
      this.debtApi.adjustBalance(d.id, d.version, Math.round(balance * 100), this.adjustKey).subscribe({
        next: r => {
          this.debts.update(i => i.map(x => x.id === r.debt.id ? r.debt : x));
          this.balanceAdjustments.update(l => [r.adjustment, ...l.filter(a => a.id !== r.adjustment.id)]);
          this.saving.set(false); this.closeDialog(); this.refresh();
          this.toast('Saldo ajustado e confirmado na conta. Nenhum pagamento foi registrado.');
        },
        error: (e: { status?: number }) => { this.saving.set(false); this.adjustMessage.set(e.status === 412 ? 'Esta dívida mudou em outra sessão. Feche, recarregue e tente de novo.' : 'Não foi possível salvar. Confira sua sessão e tente novamente.'); }
      });
      return;
    }
    if (Math.abs(diff) > 0.004) this.localState.history.push({ paymentId: Date.now(), debtId: d.id as number, name: d.name, amount: diff, date: this.todayIso.split('-').reverse().join('/'), iso: this.todayIso, kind: 'adjustment' });
    this.debts.update(items => items.map(i => i.id === d.id ? { ...i, balance, confirmedAt: this.todayIso } : i));
    this.persist(); this.refresh(); this.closeDialog();
    this.toast('Saldo ajustado e confirmado. Nenhum pagamento foi registrado.');
  }
  confirmBalance(d: Debt): void {
    if (this.accountMode()) {
      if (typeof d.id !== 'string') return;
      this.debtApi.confirmBalance(d.id).subscribe({ next: saved => { this.debts.update(i => i.map(x => x.id === saved.id ? saved : x)); this.selected.set(saved); this.refresh(); this.toast('Saldo confirmado hoje.'); }, error: () => this.toast('Não foi possível registrar a confirmação.') });
      return;
    }
    this.debts.update(items => items.map(i => i === d ? { ...i, confirmedAt: this.todayIso } : i));
    this.persist(); this.refresh(); this.selected.set(this.debts().find(x => x.id === d.id) ?? null); this.toast('Saldo confirmado hoje.');
  }
  archiveDebt(d: Debt, confirmed = false): void {
    if (!confirmed) return this.ask(this.accountMode()
      ? { title: 'Arquivar esta dívida?', text: `${d.name} sai da lista e do plano. Os registros continuam no histórico.`, label: 'Arquivar dívida', danger: true }
      : { title: 'Excluir esta dívida?', text: `${d.name} sai do plano. Os registros já feitos continuam no histórico.`, label: 'Excluir dívida', danger: true }, () => this.archiveDebt(d, true));
    if (this.accountMode()) {
      if (typeof d.id !== 'string') return;
      this.debtApi.archive(d.id).subscribe({ next: () => { this.debts.update(i => i.filter(x => x !== d)); this.closeDialog(); this.refresh(); this.toast('Dívida arquivada.'); }, error: () => this.toast('Não foi possível arquivar.') });
      return;
    }
    this.debts.update(i => i.filter(x => x !== d)); this.persist(); this.refresh(); this.closeDialog(); this.toast('Dívida excluída deste aparelho.');
  }

  // ───────── Pagamentos ─────────
  openPay(d: Debt, amount?: number): void {
    this.selected.set(d);
    const pending = typeof d.id === 'string' ? this.pendingPayments.get(d.id) : undefined;
    this.payAmount = pending ? pending.amount : r2(Math.min(amount ?? d.minimum, d.balance));
    this.payDate = pending ? pending.paidOn : localIsoDate();
    this.payKey.set(pending?.key ?? ''); this.formMessage.set('');
    this.openDialog('pay');
  }
  payAny(): void { const d = this.prioDebt() ?? this.activeDebts()[0]; if (d) this.openPay(d, this.prioDebt() ? this.prioPay() : undefined); else this.openNewDebt(); }
  submitPay(): void {
    const d = this.selected(); if (!d) return;
    const cents = Math.round(Number(this.payAmount) * 100);
    if (!Number.isFinite(cents) || cents < 1 || cents > Math.round(d.balance * 100)) { this.formMessage.set('Confira o valor: ele precisa ser positivo e não passar do saldo.'); return; }
    if (!this.payDate || this.payDate > localIsoDate()) { this.formMessage.set('Informe uma data válida que não seja futura.'); return; }
    if (!this.accountMode()) {
      const amount = cents / 100, balance = Math.max(0, r2(d.balance - amount));
      this.debts.update(items => items.map(i => i === d ? { ...i, balance } : i));
      this.localState.paid = r2(this.localState.paid + amount);
      this.localState.history.push({ paymentId: Date.now(), debtId: d.id as number, name: d.name, amount, date: this.payDate.split('-').reverse().join('/'), iso: this.payDate, kind: 'payment' });
      this.persist(); this.syncLocalPayments(); this.refresh(); this.closeDialog();
      this.toast(balance <= 0 ? 'Dívida quitada! A parcela dela pode ir para a próxima.' : 'Pagamento registrado. Seu plano foi atualizado.');
      return;
    }
    if (!this.auth.authenticated() || typeof d.id !== 'string') { this.formMessage.set('Entre na sua conta para registrar um pagamento.'); return; }
    const key = this.payKey() || (globalThis.crypto?.randomUUID?.() ?? `manual-${Date.now()}-${Math.random().toString(36).slice(2)}`);
    this.payKey.set(key); this.pendingPayments.set(d.id, { amount: cents / 100, paidOn: this.payDate, key }); this.saving.set(true);
    this.paymentApi.record(d.id, cents, this.payDate, key).subscribe({
      next: p => { this.payments.update(rows => [p, ...rows.filter(r => r.id !== p.id)]); this.pendingPayments.delete(d.id as string); this.payKey.set(''); this.saving.set(false); this.closeDialog(); this.refresh(); this.toast('Registro incluído no histórico. O saldo cadastrado não foi alterado.'); },
      error: () => { this.saving.set(false); this.formMessage.set('Não foi possível salvar. Você pode tentar de novo sem duplicar o registro.'); }
    });
  }
  undo(row: { key: string; name?: string; payment?: PaymentRecord; adjustment?: BalanceAdjustmentRecord }, confirmed = false): void {
    if (this.accountMode() && row.adjustment) {
      const a = row.adjustment;
      if (!confirmed) return this.ask({ title: 'Desfazer este ajuste?', text: `O saldo de ${row.name ?? 'esta dívida'} volta para ${money(a.previousCents / 100)}. Só dá para desfazer o ajuste mais recente de cada dívida, e só se o saldo não mudou depois dele.`, label: 'Desfazer ajuste' }, () => this.undo(row, true));
      this.debtApi.reverseAdjustment(a.id).subscribe({
        next: r => {
          this.debts.update(i => i.map(x => x.id === r.debt.id ? r.debt : x));
          this.balanceAdjustments.update(l => [r.adjustment, ...l.filter(x => x.id !== r.adjustment.id).map(x => x.id === a.id ? { ...x, status: 'REVERSED' as const, reversedById: r.adjustment.id } : x)]);
          this.refresh(); this.toast('Ajuste desfeito. O saldo voltou ao valor anterior.');
        },
        error: (e: { status?: number; error?: { message?: string } }) => this.toast(e.status === 409 && e.error?.message ? e.error.message : 'Não foi possível desfazer o ajuste.')
      });
      return;
    }
    if (this.accountMode()) {
      const p = row.payment; if (!p) return;
      if (!confirmed) return this.ask({ title: 'Desfazer este registro?', text: 'Ele fica no histórico como revertido, e o saldo cadastrado não muda.', label: 'Desfazer registro' }, () => this.undo(row, true));
      this.paymentApi.reverse(p.id).subscribe({
        next: rev => { this.payments.update(rows => [rev, ...rows.filter(r => r.id !== rev.id).map(r => r.id === p.id ? { ...r, status: 'REVERSED' as const, reversedPaymentId: rev.id } : r)]); this.refresh(); this.toast('Registro revertido.'); },
        error: () => this.toast('Não foi possível reverter.')
      });
      return;
    }
    const id = Number(row.key.replace('local-', '')), h = this.localState.history.find(x => x.paymentId === id); if (!h) return;
    const d = this.debts().find(x => x.id === h.debtId);
    if (!d) { this.toast('A dívida foi excluída. Importe uma cópia anterior para recuperar o cadastro.'); return; }
    const balance = Math.max(0, r2(h.kind === 'payment' ? d.balance + h.amount : d.balance - h.amount));
    this.debts.update(items => items.map(i => i === d ? { ...i, balance } : i));
    if (h.kind === 'payment') this.localState.paid = Math.max(0, r2(this.localState.paid - h.amount));
    this.localState.history = this.localState.history.filter(x => x !== h);
    this.persist(); this.syncLocalPayments(); this.refresh(); this.toast(h.kind === 'payment' ? 'Pagamento desfeito. O valor voltou para o saldo.' : 'Ajuste desfeito.');
  }
  private loadPayments(cursor?: string): void {
    this.paymentApi.list(100, cursor).subscribe({
      next: page => { this.payments.update(rows => cursor ? [...rows, ...page.items.filter(i => !rows.some(r => r.id === i.id))] : page.items); this.nextPaymentCursor.set(page.nextCursor); this.refresh(); },
      error: () => this.toast('Não foi possível carregar o histórico de pagamentos.')
    });
  }
  private loadAdjustments(): void {
    this.debtApi.listAdjustments().subscribe({ next: rows => this.balanceAdjustments.set(rows), error: () => this.balanceAdjustments.set([]) });
  }
  loadMorePayments(): void { const c = this.nextPaymentCursor(); if (c) this.loadPayments(c); }

  // ───────── Plano ─────────
  setMethod(m: Method): void { this.method.set(m); this.persist(); this.refresh(); this.toast(`Plano atualizado para ${m === 'snow' ? 'bola de neve' : 'avalanche'}.`); }
  updatePlanBudget(): void {
    if (!Number.isFinite(Number(this.monthly)) || Number(this.monthly) < 0) { this.toast('Informe um valor mensal válido.'); return; }
    this.persist(); this.refresh(); this.toast('Plano atualizado.');
  }
  hypothesis(): LocalEngineResult { return this.E.simulate(this.engineDebts(), Number(this.monthly) || 0, this.method(), { unknownRate: Math.max(0, Number(this.unknownRate) || 0) }); }
  onHypothesis(): void { if (Number.isFinite(Number(this.unknownRate)) && this.unknownRate >= 0 && this.unknownRate <= 100) this.persist(); }
  orderSteps(): Array<{ d: EngineDebt; ev?: { month: number } }> { const r = this.D().sim; return this.E.order(this.engineDebts(), this.method()).map(d => ({ d, ev: r.events.find(e => e.id === d.id) })); }
  hasEssential(): boolean { return this.activeDebts().some(x => x.essential); }
  strategyDiff(): number { return Math.abs(this.D().snow.interest - this.D().aval.interest); }
  confBadge(): string { const l = this.D().conf.level; return l === 'alta' ? 'badge-ok' : l === 'baixa' ? 'badge-danger' : 'badge-warn'; }
  printPlan(): void { setTimeout(() => window.print(), 50); }
  savePlanVersion(): void {
    this.account.savePlan(this.method(), Math.round((Number(this.monthly) || 0) * 100), Math.max(0, Number(this.unknownRate) || 0)).subscribe({
      next: p => { this.savedPlan.set(p); this.toast(`Versão ${p.version} do plano guardada na conta.`); },
      error: () => this.toast('Não foi possível guardar o plano.')
    });
  }

  // ───────── Simulador ─────────
  install(): void { const p = this.deferredInstall; this.deferredInstall = null; this.canInstall.set(false); p?.prompt().catch(() => undefined); }
  resetScenario(): void { this.scenario = { monthly: Number(this.monthly) || 0, extra: 0, method: this.method(), events: [] }; }
  addPreset(i: number): void { this.scenario.events = [...this.scenario.events, { id: Date.now() + i, ...this.presets[i][1] }]; }
  addEvent(): void { this.scenario.events = [...this.scenario.events, { id: Date.now(), kind: 'in', amount: 100, from: 1, len: 1 }]; }
  removeEvent(id: number): void { this.scenario.events = this.scenario.events.filter(e => e.id !== id); }
  private adjustments(sc: Scenario) { return sc.events.map(e => { const from = Math.max(1, Math.floor(Number(e.from) || 1)); return { from, to: from + Math.max(1, Math.floor(Number(e.len) || 1)) - 1, amount: (e.kind === 'out' ? -1 : 1) * Math.max(0, Number(e.amount) || 0) }; }); }
  labResult(): LocalEngineResult { const sc = this.scenario; return this.E.simulate(this.engineDebts(), Math.max(0, Number(sc.monthly) || 0), sc.method, { extra: Math.max(0, Number(sc.extra) || 0), adjustments: this.adjustments(sc) }); }
  applyScenario(): void {
    this.monthly = Math.max(0, Number(this.scenario.monthly) || 0); this.method.set(this.scenario.method);
    this.persist(); this.refresh(); this.toast('Valor mensal e estratégia aplicados. Extra e eventos não foram registrados.');
  }
  private readLocalScenarios(): LocalScenario[] { return (this.localState.scenarios as LocalScenario[]) ?? []; }
  savedScenarios(): Array<{ id: string | number; name: string; sub: string; scenario: Scenario }> {
    if (this.accountMode()) return this.accountScenarios().map(s => {
      const adj = (s.parameters as unknown as { adjustments?: Array<{ from: number; to: number | null; amountCents: number }> }).adjustments ?? [];
      const events: LabEvent[] = adj.map((a, i) => ({ id: i + 1, kind: a.amountCents < 0 ? 'out' : 'in', amount: Math.abs(a.amountCents) / 100, from: a.from, len: (a.to ?? a.from) - a.from + 1 }));
      return { id: s.id, name: s.name, sub: `${money(s.parameters.budgetCents / 100)} por mês · ${s.parameters.method === 'snow' ? 'bola de neve' : 'avalanche'}${events.length ? ' · ' + events.length + ' evento' + (events.length > 1 ? 's' : '') : ''} · ${s.result.ok ? s.result.months + ' meses quando salvo' : 'sem previsão quando salvo'}`,
        scenario: { monthly: s.parameters.budgetCents / 100, extra: (s.parameters.extraCents ?? 0) / 100, method: s.parameters.method, events } };
    });
    return this.localScenarios().map(x => ({
      id: x.id, name: x.name, sub: `${money(x.monthly)} por mês · ${x.method === 'snow' ? 'bola de neve' : 'avalanche'}${x.events.length ? ' · ' + x.events.length + ' evento' + (x.events.length > 1 ? 's' : '') : ''}${x.extra ? ' · extra ' + money(x.extra) : ''}`,
      scenario: { monthly: x.monthly, extra: x.extra, method: x.method, events: x.events.map((e, i) => ({ id: i + 1, kind: e.amount < 0 ? 'out' as const : 'in' as const, amount: Math.abs(e.amount), from: e.from, len: e.to - e.from + 1 })) }
    }));
  }
  loadScenario(s: Scenario): void { this.scenario = { ...s, events: s.events.map(e => ({ ...e })) }; this.toast('Cenário carregado.'); }
  saveScenario(): void {
    const name = this.scenarioName.trim().slice(0, 50) || `Cenário de ${this.formatDate(this.todayIso)}`, sc = this.scenario, adj = this.adjustments(sc);
    if (this.accountMode()) {
      this.account.saveScenario({ name, method: sc.method, budgetCents: Math.round(Math.max(0, Number(sc.monthly) || 0) * 100), extraCents: Math.round(Math.max(0, Number(sc.extra) || 0) * 100), adjustments: adj.map(a => ({ from: a.from, to: a.to, amountCents: Math.round(a.amount * 100) })) }).subscribe({
        next: saved => { this.accountScenarios.update(l => [saved, ...l]); this.scenarioName = ''; this.toast('Cenário guardado na conta.'); },
        error: (e: { status?: number }) => this.toast(e.status === 409 ? 'Limite de 20 cenários. Apague um antes.' : 'Não foi possível guardar o cenário.')
      });
      return;
    }
    if (this.localScenarios().length >= 20) { this.toast('Limite de 20 cenários. Apague um antes.'); return; }
    const next: LocalScenario[] = [{ id: Date.now(), name, monthly: Math.max(0, Number(sc.monthly) || 0), method: sc.method, extra: Math.max(0, Number(sc.extra) || 0), events: adj.map((a, i) => ({ label: sc.events[i].kind === 'out' ? 'Saída' : 'Entrada', amount: a.amount, from: a.from, to: a.to })) }, ...this.localScenarios()];
    this.localScenarios.set(next); this.localState.scenarios = next; this.local.save(this.localState); this.scenarioName = ''; this.toast('Cenário guardado neste aparelho.');
  }
  deleteScenario(id: string | number): void {
    if (this.accountMode()) { this.account.deleteScenario(String(id)).subscribe({ next: () => this.accountScenarios.update(l => l.filter(s => s.id !== id)), error: () => this.toast('Não foi possível apagar.') }); return; }
    const next = this.localScenarios().filter(s => s.id !== id); this.localScenarios.set(next); this.localState.scenarios = next; this.local.save(this.localState);
  }

  // ───────── Negociar ─────────
  ensureNegDebt(): void { const act = this.activeDebts(); if (!act.some(d => String(d.id) === this.neg.id)) this.neg.id = String(act[0]?.id ?? ''); this.regenMessage(); }
  negDebt(): Debt | null { return this.activeDebts().find(d => String(d.id) === this.neg.id) ?? null; }
  negResult() {
    const deb = this.negDebt(), d = this.D(); if (!deb) return null;
    const cash = Number(this.neg.cash) || 0, entry = Number(this.neg.entry) || 0, parcel = Number(this.neg.parcel) || 0, n = Math.max(1, Math.min(600, Math.round(Number(this.neg.installments) || 1)));
    if (!(cash > 0 || parcel > 0)) return { has: false as const };
    const room = Math.max(0, d.avail - (d.mins - deb.minimum)), instTotal = entry + parcel * n;
    const disc = cash > 0 && deb.balance > 0 ? (1 - cash / deb.balance) * 100 : 0;
    const pv = cash - entry, rate = cash > 0 && parcel > 0 && pv > 0 ? this.E.impliedRate(pv, parcel, n) : null;
    const c = this.E.compareAgreement(this.engineDebts(), this.engineId(deb), { entry, parcel, installments: n, cash }, Number(this.monthly) || 0, this.method());
    const best = c.base.ok && c.installment?.ok && c.cash?.ok ? (c.cash.cost <= c.installment.cost ? 'à vista' : 'parcelado') : null;
    return { has: true as const, deb, cash, entry, parcel, n, room, instTotal, disc, rate, annual: rate === null ? 0 : (Math.pow(1 + rate / 100, 12) - 1) * 100, c, best };
  }
  regenMessage(): void {
    const deb = this.negDebt(); if (!deb) { this.negMessageText = ''; return; }
    const cash = Number(this.neg.cash) || 0, entry = Number(this.neg.entry) || 0, parcel = Number(this.neg.parcel) || 0, n = Number(this.neg.installments) || 1;
    const parts = [`Olá! Quero negociar minha dívida referente a ${deb.name}.`, 'Vocês podem informar o saldo atualizado, uma proposta para quitação à vista e uma opção parcelada?'];
    if (cash > 0 || parcel > 0) parts.push(`Recebi ${cash > 0 ? 'uma proposta à vista de ' + money(cash) : ''}${cash > 0 && parcel > 0 ? ' e ' : ''}${parcel > 0 ? 'uma proposta parcelada de ' + (entry > 0 ? money(entry) + ' de entrada mais ' : '') + n + ' parcelas de ' + money(parcel) : ''}. Posso receber essas condições por escrito?`);
    parts.push('Preciso do custo total, das condições do desconto e do que acontece se uma parcela atrasar. Também quero o comprovante de quitação ao final. Obrigado.');
    this.negMessageText = parts.join(' ');
  }
  copyMessage(): void { navigator.clipboard?.writeText(this.negMessageText).then(() => this.toast('Mensagem copiada. Nada foi enviado.'), () => this.toast('Não foi possível copiar. Selecione o texto e copie.')); }
  gotoNegotiate(d?: Debt): void { if (d) this.neg.id = String(d.id); this.go('negotiate'); }

  // ───────── Calendário ─────────
  calendarView() {
    const base = new Date(this.now.getFullYear(), this.now.getMonth() + this.calOffset, 1), y = base.getFullYear(), m = base.getMonth();
    const s = this.modelState(), c = this.M().calendar({ ...s, debts: s.debts.filter(x => Number.isFinite(x.day!)) }, y, m), isCur = this.calOffset === 0;
    const cells: Array<{ day: number | null; today: boolean; items: Array<{ type: string; name: string; essential?: boolean }>; extra: number; label: string | null }> = [];
    for (let i = 0; i < c.firstWeekday; i++) cells.push({ day: null, today: false, items: [], extra: 0, label: null });
    for (let day = 1; day <= c.dim; day++) { const it = c.days[day] || []; cells.push({ day, today: isCur && day === this.now.getDate(), items: it.slice(0, 2), extra: Math.max(0, it.length - 2), label: it.length ? `Dia ${day}: ${it.map(x => x.name).join(', ')}` : null }); }
    const tot = c.weeks.reduce((a, v) => a + v, 0), maxw = Math.max(...c.weeks, 1);
    return { y, m, monthName: this.M().MONTHS_FULL[m], cells, weeks: c.weeks, heaviest: c.heaviest, dim: c.dim, tot, maxw };
  }
  upcoming(): Array<{ d: Debt; days: number; date: Date }> {
    return this.activeDebts().filter(d => !!d.dueDay).map(d => { const nd = this.M().nextDue(d.dueDay!, this.now); return { d, days: nd.days, date: nd.date }; }).sort((a, b) => a.days - b.days).slice(0, 6);
  }
  paidThisWeek(): PaymentRecord[] {
    const start = new Date(this.now.getFullYear(), this.now.getMonth(), this.now.getDate() - this.now.getDay()), end = new Date(start.getFullYear(), start.getMonth(), start.getDate() + 7);
    return this.payments().filter(p => p.source === 'MANUAL' && p.status === 'RECORDED' && new Date(p.paidOn + 'T00:00:00') >= start && new Date(p.paidOn + 'T00:00:00') < end);
  }
  hasUnscheduled(): boolean { return this.activeDebts().some(d => !d.dueDay); }
  /** ICS pelo model.js de referência: 12 eventos por dívida, alarme de 1 dia, linhas dobradas em 75 bytes. */
  exportIcs(): void {
    const debts = this.api.toEngine(this.activeDebts().filter(d => !!d.dueDay)); if (!debts.length) return;
    this.download(this.M().ics({ debts }, new Date(), { values: this.icsValues }), 'quita-vencimentos.ics', 'text/calendar;charset=utf-8');
    this.toast('Arquivo de lembretes baixado.');
  }
  private download(text: string, name: string, type: string): void {
    const url = URL.createObjectURL(new Blob([text], { type })), a = document.createElement('a');
    a.href = url; a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  // ───────── Orçamento ─────────
  budgetVerdict(): { cls: string; icon: string; title: string; text: string } {
    const inc = Number(this.income) || 0, e = Number(this.expenses) || 0, r = Number(this.reserve) || 0, b = Number(this.monthly) || 0, av = Math.max(0, inc - e - r), free = inc - e - r - b;
    return inc <= 0 ? { cls: 'callout-soft', icon: 'info', title: 'Comece pela renda', text: 'Informe quanto entra por mês. Se varia, use um valor que você consegue cumprir.' }
      : e + r > inc ? { cls: 'callout-danger', icon: 'alert', title: 'Essencial e reserva passam da renda', text: 'Revise os valores antes de aumentar os pagamentos.' }
      : b > av ? { cls: 'callout-warn', icon: 'alert', title: 'O plano passa do disponível', text: `Faltam ${money(b - av)}. Teste um valor menor ou revise o essencial.` }
      : { cls: 'callout-ok', icon: 'check', title: 'Um plano possível é um plano sustentável', text: `Sobram ${money(free)} depois do plano.` };
  }
  availableNow(): number { return Math.max(0, (Number(this.income) || 0) - (Number(this.expenses) || 0) - (Number(this.reserve) || 0)); }
  marginNow(): number { return (Number(this.income) || 0) - (Number(this.expenses) || 0) - (Number(this.reserve) || 0) - (Number(this.monthly) || 0); }
  varIncomeText(): string {
    const v = this.varIncome.split(/[;,\s]+/).map(x => Number(x.replace(/\./g, '').replace(',', '.'))).filter(x => Number.isFinite(x) && x > 0);
    if (v.length < 2) return 'Digite pelo menos dois meses para ver a média e a menor renda.';
    const avg = v.reduce((a, x) => a + x, 0) / v.length, min = Math.min(...v);
    return `Média de ${money(avg)} e menor renda de ${money(min)}. Para um plano seguro, use um valor perto da menor renda.`;
  }
  useAvailable(): void { this.monthly = this.availableNow(); this.persist(); this.refresh(); this.toast('O plano agora usa o disponível.'); }
  saveBudget(): void {
    this.budgetMessage.set('');
    const vals = [this.income, this.expenses, this.reserve, this.monthly].map(Number);
    if (vals.some(v => !Number.isFinite(v) || v < 0)) { this.budgetMessage.set('Preencha os valores com números iguais ou maiores que zero.'); return; }
    if (this.incomeDay !== null && String(this.incomeDay) !== '' && (!Number.isInteger(Number(this.incomeDay)) || this.incomeDay < 1 || this.incomeDay > 31)) { this.budgetMessage.set('O dia de recebimento deve estar entre 1 e 31.'); return; }
    if (String(this.incomeDay) === '') this.incomeDay = null;
    if (!this.accountMode()) { this.persist(); this.refresh(); this.toast('Orçamento salvo.'); return; }
    if (this.sessionExpired()) { this.budgetMessage.set('Sua sessão expirou. Entre novamente para salvar.'); return; }
    if (vals[1] + vals[2] > vals[0]) { this.budgetMessage.set('Na conta, essenciais e reserva não podem passar da renda.'); return; }
    const input: BudgetInput = { incomeCents: Math.round(vals[0] * 100), essentialsCents: Math.round(vals[1] * 100), reserveCents: Math.round(vals[2] * 100), payDay: this.incomeDay };
    (this.budgetVersion === null ? this.budgetApi.create(input) : this.budgetApi.update(input, this.budgetVersion)).subscribe({
      next: r => { if (r.body) this.budgetVersion = r.body.version; this.persist(); this.refresh(); this.toast('Orçamento salvo na conta.'); },
      error: (e: { status?: number }) => this.budgetMessage.set(e.status === 412 ? 'O orçamento mudou em outra sessão. Recarregue antes de salvar.' : 'Não foi possível salvar o orçamento.')
    });
  }
  private loadBudget(): void {
    this.budgetApi.get().subscribe({
      next: r => { const b = r.body; if (b) { this.income = b.incomeCents / 100; this.expenses = b.essentialsCents / 100; this.reserve = b.reserveCents / 100; this.incomeDay = b.payDay; this.budgetVersion = b.version; if (!this.monthly) this.monthly = this.availableNow(); this.refresh(); } },
      error: () => { this.budgetVersion = null; }
    });
  }
  private loadAccountDebts(): void {
    this.debtApi.list().subscribe({
      next: debts => { this.debts.set(debts); this.apiConnected.set(true); this.refresh(); this.ensureNegDebt(); },
      error: () => { this.debts.set([]); this.apiConnected.set(false); this.toast('Não foi possível carregar os dados da conta.'); this.refresh(); }
    });
  }
  private loadAccountExtras(): void {
    this.account.currentPlan().subscribe({ next: p => this.savedPlan.set(p), error: () => this.savedPlan.set(null) });
    this.account.scenarios().subscribe({ next: l => this.accountScenarios.set(l), error: () => this.accountScenarios.set([]) });
    this.account.consents().subscribe({ next: l => this.consents.set(l), error: () => this.consents.set([]) });
  }

  // ───────── Conexões (estado real vindo do servidor) e explicação calculada ─────────
  loadConnections(): void { this.account.connections().subscribe({ next: v => this.connectionsView.set(v), error: () => this.connectionsView.set(null) }); }
  connectionLabel(s: ConnectionItem['status']): string {
    return ({ NAO_CONECTADO: 'Não conectado', AGUARDANDO_CONSENTIMENTO: 'Aguardando consentimento', CONECTADO: 'Conectado', ATUALIZANDO: 'Atualizando', DESATUALIZADO: 'Desatualizado', ERRO: 'Com erro', EXPIRADO: 'Expirado', REVOGADO: 'Revogado' } as const)[s];
  }
  connectionBadge(s: ConnectionItem['status']): string { return s === 'CONECTADO' ? 'badge-ok' : s === 'ERRO' || s === 'EXPIRADO' ? 'badge-danger' : s === 'REVOGADO' || s === 'NAO_CONECTADO' ? 'badge-quiet' : 'badge-warn'; }
  startConnection(provider: string): void {
    const institution = this.newInstitution.trim(); if (!institution) { this.toast('Informe a instituição.'); return; }
    this.account.startConnection(provider, institution).subscribe({
      next: r => { this.toast('Você será levado ao ambiente do provedor para autorizar.'); window.location.assign(r.redirectUrl); },
      error: () => this.toast('Não foi possível iniciar a conexão.')
    });
  }
  revokeConnection(c: ConnectionItem, confirmed = false): void {
    if (!confirmed) return this.ask({ title: `Revogar o acesso a ${c.institution}?`, text: 'Novas coletas param. Os dados já importados continuam até você apagá-los.', label: 'Revogar acesso', danger: true }, () => this.revokeConnection(c, true));
    this.account.revokeConnection(c.id).subscribe({ next: () => { this.loadConnections(); this.toast('Acesso revogado.'); }, error: () => this.toast('Não foi possível revogar.') });
  }
  explainOnServer(): void {
    this.account.explain(this.method(), Math.round((Number(this.monthly) || 0) * 100)).subscribe({ next: e => this.explanation.set(e), error: () => this.toast('Não foi possível obter a explicação do servidor.') });
  }

  // ───────── Paleta de comandos ─────────
  commands(): Command[] {
    const all: Command[] = [
      ...(Object.keys(PAGES) as Screen[]).map(k => ({ icon: PAGES[k][1], label: 'Ir para ' + (k === 'accounts' ? 'Contas e conexões' : k === 'lab' ? 'Simulador' : k === 'save' ? 'Guardar e investir' : PAGES[k][0]), run: () => this.go(k) })),
      { icon: 'plus', label: 'Nova dívida', run: () => this.openNewDebt() },
      { icon: 'check', label: 'Registrar pagamento', run: () => this.payAny() },
      { icon: 'refresh', label: 'Este mês está apertado', run: () => this.openDialog('tight') },
      { icon: this.privacy() ? 'eye' : 'eyeOff', label: this.privacy() ? 'Mostrar valores' : 'Modo discreto', run: () => this.togglePrivacy() },
      { icon: 'moon', label: 'Alternar tema', run: () => this.cycleTheme() },
      { icon: 'download', label: 'Exportar dados', run: () => this.exportData() },
      { icon: 'print', label: 'Imprimir plano', run: () => { this.go('plan'); this.printPlan(); } }
    ];
    const q = this.paletteQuery.trim().toLowerCase();
    return q ? all.filter(c => c.label.toLowerCase().includes(q)) : all;
  }
  openPalette(): void {
    this.paletteQuery = ''; this.paletteIndex.set(0); this.openDialog('palette');
    setTimeout(() => document.getElementById('pal-q')?.focus(), 30);
  }
  paletteKey(e: KeyboardEvent): void {
    const n = this.commands().length;
    if (e.key === 'ArrowDown') { e.preventDefault(); this.paletteIndex.set(Math.min(n - 1, this.paletteIndex() + 1)); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); this.paletteIndex.set(Math.max(0, this.paletteIndex() - 1)); }
    else if (e.key === 'Enter') { e.preventDefault(); this.runCommand(this.paletteIndex()); }
  }
  runCommand(i: number): void { const c = this.commands()[i]; if (!c) return; this.closeDialog(); setTimeout(() => c.run(), 30); }

  // ───────── Apresentação e login ─────────
  introNext(): void { if (this.introStep() < this.INTRO.length - 1) this.introStep.update(i => i + 1); else this.introStart(); }
  introStart(): void { this.entry.set(null); this.openWizard(); }
  openAuth(tab: 'in' | 'up' = 'in'): void { this.closeDialog(); this.authTab.set(tab); this.authError.set(''); this.entry.set('auth'); setTimeout(() => document.querySelector<HTMLElement>('#auth-h')?.focus()); }
  closeAuth(): void { this.authError.set(''); this.entry.set(!this.accountMode() && !this.localState.onboarded ? 'intro' : null); }
  async authSubmit(): Promise<void> {
    const email = this.authEmail.trim();
    if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { this.authError.set('Confira o e-mail digitado.'); return; }
    if (!this.auth.configured()) { this.authError.set('O login não está configurado neste ambiente.'); return; }
    this.authBusy.set(true); this.authError.set('');
    try { await this.auth.login({ email, signup: this.authTab() === 'up' }); }
    catch { this.authError.set('Não foi possível abrir a página de login. Verifique a conexão e tente de novo.'); }
    finally { this.authBusy.set(false); }
  }

  // ───────── Introdução em passos ─────────
  openWizard(): void {
    const name = this.localState.name && this.localState.name !== 'Meu espaço' && !this.localState.demo ? this.localState.name : '';
    this.wiz = { step: 0, name, income: null, expenses: null, reserve: null, budget: null, debts: [] };
    this.wizDebt = { name: '', balance: null, minimum: null, rate: null, day: 10 }; this.wizMessage.set('');
    setTimeout(() => this.openDialog('wizard'));
  }
  wizHasData(): boolean { return !this.localState.demo && (this.localState.debts.length > 0 || this.localState.income > 0); }
  wizAvailable(): number { return Math.max(0, (Number(this.wiz.income) || 0) - (Number(this.wiz.expenses) || 0) - (Number(this.wiz.reserve) || 0)); }
  wizMins(): number { return this.wiz.debts.reduce((a, d) => a + d.minimum, 0); }
  wizDemo(): void { this.localState.onboarded = true; this.persist(); this.closeDialog(); this.toast('Explorando com exemplos. Você pode começar com seus números em Meu espaço.'); }
  wizBack(): void { this.wiz.step = Math.max(0, this.wiz.step - 1); this.wizMessage.set(''); }
  wizMonth(): void {
    const inc = Number(this.wiz.income), exp = Number(this.wiz.expenses), res = this.wiz.reserve === null ? 0 : Number(this.wiz.reserve);
    if (!(inc > 0) || !(exp >= 0) || !(res >= 0) || this.wiz.expenses === null) { this.wizMessage.set('Informe a renda e as despesas essenciais.'); return; }
    this.wiz.reserve = res; this.wizMessage.set(''); this.wiz.step = 2;
  }
  wizAddDebt(): void {
    const d = this.wizDebt, name = d.name.trim(), balance = Number(d.balance), minimum = Number(d.minimum), day = Number(d.day);
    const rate = d.rate === null || String(d.rate) === '' ? null : Number(d.rate);
    if (!name || !(balance > 0) || !(minimum >= 0) || d.minimum === null || !Number.isInteger(day) || day < 1 || day > 31 || (rate !== null && !(rate >= 0 && rate <= 100))) { this.wizMessage.set('Informe nome, saldo, parcela e um dia entre 1 e 31.'); return; }
    this.wiz.debts = [...this.wiz.debts, { name, balance: r2(balance), minimum: r2(minimum), rate, day }];
    this.wizDebt = { name: '', balance: null, minimum: null, rate: null, day: 10 }; this.wizMessage.set('');
  }
  wizNext(): void { this.wiz.step = 3; this.wiz.budget = r2(this.wizAvailable() > 0 ? this.wizAvailable() : this.wizMins()); this.wizMessage.set(''); }
  wizFinish(): void {
    const b = Number(this.wiz.budget); if (!(b >= 0)) { this.wizMessage.set('Informe o valor do plano.'); return; }
    const st = this.local.blank({ name: this.wiz.name.trim() || 'Meu espaço', theme: this.theme(), privacy: this.privacy(), method: this.method(), unknownRate: Number(this.unknownRate) || 5 });
    st.income = r2(Number(this.wiz.income)); st.expenses = r2(Number(this.wiz.expenses)); st.reserve = r2(Number(this.wiz.reserve) || 0); st.budget = r2(b);
    st.debts = this.wiz.debts.map((x, i) => ({ id: i + 1, name: x.name, balance: x.balance, minimum: x.minimum, rate: x.rate, day: x.day, essential: false, confirmedAt: null }));
    this.local.save(st); this.reloadFromLocal(st); this.closeDialog(); this.go('home'); this.toast('Seu espaço está pronto. Este é o seu primeiro passo.');
  }

  // ───────── Meu espaço: exportar, importar, recomeçar, conta ─────────
  exportData(): void {
    if (this.accountMode()) {
      this.account.exportAll().subscribe({ next: data => { this.download(JSON.stringify(data, null, 2), `quita-conta-${this.todayIso}.json`, 'application/json'); this.toast('Cópia completa da conta baixada.'); }, error: () => this.toast('Não foi possível exportar.') });
      return;
    }
    this.persist(); this.download(JSON.stringify({ ...JSON.parse(this.local.toJSON(this.localState)), guardar: this.sv.readLocal() }, null, 2), `quita-${this.todayIso}.json`, 'application/json'); this.toast('Cópia baixada. Guarde em lugar seguro.');
  }
  previewImport(event: Event): void {
    const input = event.target as HTMLInputElement, file = input.files?.[0]; this.importPreview.set(null); if (!file) return;
    if (file.size > 5_000_000) { this.toast('O arquivo é grande demais para uma cópia do Quita.'); input.value = ''; return; }
    file.text().then(text => {
      let raw: unknown; try { raw = JSON.parse(text); } catch { this.toast('O arquivo não é um JSON válido.'); return; }
      const r = this.local.normalize(raw); if (!r.ok) { this.toast(r.error); return; }
      this.importPreview.set({ debts: r.state.debts.length, history: r.state.history.length, state: r.state, savings: normalizeSavings((raw as Record<string, unknown>)['guardar']) });
    }).finally(() => { input.value = ''; });
  }
  confirmImport(): void { const p = this.importPreview(); if (!p) return; this.local.save(p.state); if (p.savings) this.sv.replaceLocal(p.savings); this.reloadFromLocal(p.state); this.importPreview.set(null); this.toast('Dados importados.'); }
  startEmpty(confirmed = false): void {
    if (!confirmed) return this.ask({ title: 'Começar com seus números?', text: 'Isto remove as dívidas, o orçamento e o histórico atuais deste aparelho. As preferências de aparência ficam.', label: 'Começar meu plano', backup: !this.demo() }, () => this.startEmpty(true));
    const fresh = this.local.blank({ name: this.demo() ? 'Meu espaço' : this.profileName, theme: this.theme(), privacy: this.privacy(), method: this.method(), unknownRate: Number(this.unknownRate) || 5 });
    this.local.save(fresh); this.reloadFromLocal(fresh); this.go('budget'); this.toast('Pronto. Comece pelo orçamento e depois cadastre as dívidas.');
  }
  restoreDemo(confirmed = false): void { if (!confirmed) return this.ask({ title: 'Restaurar os exemplos?', text: 'Isso substitui os seus dados atuais deste aparelho pelos dados de exemplo.', label: 'Restaurar exemplos', backup: !this.demo() }, () => this.restoreDemo(true)); const s = this.local.defaults(); this.local.save(s); this.reloadFromLocal(s); this.toast('Exemplos restaurados.'); }
  eraseLocal(confirmed = false): void {
    if (!confirmed) return this.ask({ title: 'Apagar os dados deste navegador?', text: 'Dívidas, pagamentos, cenários e caixinhas serão removidos, incluindo as cópias antigas guardadas pelo app. Arquivos que você exportou não são apagados.', label: 'Apagar dados', danger: true, backup: true }, () => this.eraseLocal(true));
    const ok = this.local.eraseAll(); this.sv.eraseLocal(); this.reloadFromLocal(this.local.defaults()); this.toast(ok ? 'Dados apagados deste navegador.' : 'Não foi possível apagar.');
  }
  activeSyncConsent(): Consent | null { return this.consents().find(c => c.purpose === 'DATA_SYNC' && !c.revokedAt && c.termsVersion === DATA_SYNC_TERMS) ?? null; }
  hasLocalData(): boolean { return (!this.localState.demo && this.localState.debts.length > 0) || this.sv.readLocal().goals.length > 0; }
  private localImportPayload(): ImportPayload {
    const s = this.localState;
    return {
      budget: s.income > 0 ? { incomeCents: Math.round(s.income * 100), essentialsCents: Math.round(s.expenses * 100), reserveCents: Math.round(s.reserve * 100), payDay: s.incomeDay } : null,
      debts: s.debts.map(d => ({ importKey: `local:${d.id}`, name: d.name, balanceCents: Math.round(d.balance * 100), monthlyRate: d.rate, minimumCents: Math.round(d.minimum * 100), dueDay: d.day, essentialRisk: d.essential, confirmedAt: d.confirmedAt })),
      payments: s.history.filter(h => h.kind === 'payment' && h.debtId !== null && h.iso).map(h => ({ importKey: `import:local:${h.paymentId}`, debtImportKey: `local:${h.debtId}`, amountCents: Math.round(h.amount * 100), paidOn: h.iso! })),
      ...this.sv.importPayload()
    };
  }
  startSync(): void { this.syncReport.set(null); if (this.activeSyncConsent()) { this.syncStep.set('preview'); this.previewSync(); } else this.syncStep.set('consent'); }
  grantSyncConsent(): void {
    if (!this.syncAgree) { this.toast('Marque a autorização para continuar.'); return; }
    this.account.grantSync().subscribe({ next: c => { this.consents.update(l => [c, ...l.filter(x => x.id !== c.id).map(x => x.purpose === c.purpose && !x.revokedAt ? { ...x, revokedAt: c.grantedAt } : x)]); this.syncStep.set('preview'); this.previewSync(); }, error: () => this.toast('Não foi possível registrar a autorização.') });
  }
  private previewSync(): void { this.account.previewImport(this.localImportPayload()).subscribe({ next: r => this.syncReport.set(r), error: () => this.toast('Os dados deste aparelho não passaram na validação do servidor.') }); }
  confirmSync(): void {
    this.account.importData(this.localImportPayload()).subscribe({
      next: r => { this.syncReport.set(r); this.syncStep.set('done'); this.loadAccountDebts(); this.loadBudget(); this.loadPayments(); this.loadAdjustments(); this.sv.reload(); this.toast('Dados enviados para a conta. A cópia deste aparelho foi mantida.'); },
      error: (e: { status?: number }) => this.toast(e.status === 403 ? 'A autorização não está ativa. Autorize novamente.' : 'Não foi possível enviar os dados.')
    });
  }
  revokeConsent(c: Consent, confirmed = false): void {
    if (!confirmed) return this.ask({ title: 'Revogar a autorização?', text: 'Novos envios ficam bloqueados. Os dados já enviados continuam na conta até você apagá-los.', label: 'Revogar autorização', danger: true }, () => this.revokeConsent(c, true));
    this.account.revoke(c.id).subscribe({ next: () => this.consents.update(l => l.map(x => x.id === c.id ? { ...x, revokedAt: new Date().toISOString() } : x)), error: () => this.toast('Não foi possível revogar.') });
  }
  eraseAccountData(confirmed = false): void {
    if (this.eraseText.trim() !== ERASE_CONFIRMATION) return;
    if (!confirmed) return this.ask({ title: 'Apagar os dados da conta?', text: 'Dívidas, orçamento, pagamentos, planos, cenários, caixinhas e autorizações da conta serão removidos.', label: 'Apagar dados da conta', danger: true, backup: true }, () => this.eraseAccountData(true));
    this.account.eraseAll().subscribe({
      next: () => { this.eraseText = ''; this.debts.set([]); this.payments.set([]); this.balanceAdjustments.set([]); this.accountScenarios.set([]); this.consents.set([]); this.savedPlan.set(null); this.income = 0; this.expenses = 0; this.reserve = 0; this.incomeDay = null; this.monthly = 0; this.budgetVersion = null; this.sv.clearAccount(); this.refresh(); this.toast('Dados da conta apagados. O login no provedor continua existindo.'); },
      error: () => this.toast('Não foi possível apagar os dados da conta.')
    });
  }
}
