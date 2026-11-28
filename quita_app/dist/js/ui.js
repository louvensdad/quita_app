/* Quita · componentes de interface: ícones, formatação, gráficos calculados, diálogos e avisos */
(function (root) {
  'use strict';
  const Mo = root.QuitaModel;
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const money = Mo.money;
  const M = n => `<span class="money">${esc(money(n))}</span>`;
  const num = (n, d = 2) => Number(n).toLocaleString('pt-BR', { maximumFractionDigits: d });
  const pct = n => num(n, 2) + '%';
  const short = v => { const a = Math.abs(v); return a >= 1000 ? (v / 1000).toLocaleString('pt-BR', { maximumFractionDigits: a >= 10000 ? 0 : 1 }) + ' mil' : num(v, 0); };

  const ICONS = {
    home: 'M3 11.5 12 4l9 7.5M5.5 10v10h4.5v-6h4v6h4.5V10',
    debts: 'M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6M9 16h3',
    plan: 'M4 19V9M10 19V5M16 19v-7M22 19H2',
    lab: 'M9 3h6M10 3v6l-5.5 9.5A1.5 1.5 0 0 0 5.8 21h12.4a1.5 1.5 0 0 0 1.3-2.5L14 9V3M8 15h8',
    negotiate: 'M3 12l4.5-4.5 4 1 3-3 6.5 6.5-8 8L3 12zM9 14l2 2M12 12l2.5 2.5',
    calendar: 'M4 6.5h16V20H4zM4 10.5h16M8.5 3.5v5M15.5 3.5v5',
    budget: 'M3 7h18v12H3zM3 11h18M7 15h3',
    link: 'M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3A4 4 0 0 0 11 18.7l1-1',
    user: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 21c.8-4 4-6 8-6s7.2 2 8 6',
    plus: 'M12 5v14M5 12h14',
    check: 'M5 12.5l4.5 4.5L19 7.5',
    alert: 'M12 3.5 2.5 20h19L12 3.5zM12 10v5M12 17.5v.5',
    info: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 11v5.5M12 7.5v.5',
    eye: 'M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
    eyeOff: 'M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c6.4 0 10 7 10 7a17 17 0 0 1-3.2 4M6.5 6.8C3.8 8.6 2 12 2 12s3.6 7 10 7c1.6 0 3-.4 4.3-1M9.9 9.9a3 3 0 0 0 4.2 4.2',
    search: 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM20 20l-4-4',
    moon: 'M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z',
    sun: 'M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM12 2.5v2.5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3l1.8 1.8M16.9 16.9l1.8 1.8M5.3 18.7l1.8-1.8M16.9 7.1l1.8-1.8',
    download: 'M12 4v11M7 11l5 5 5-5M5 20h14',
    upload: 'M12 16V5M7 9l5-5 5 5M5 20h14',
    more: 'M5 12h.01M12 12h.01M19 12h.01',
    chevron: 'M9 6l6 6-6 6',
    close: 'M6 6l12 12M18 6 6 18',
    spark: 'M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8zM19 16l.8 2.2L22 19l-2.2.8L19 22l-.8-2.2L16 19l2.2-.8z',
    shield: 'M12 3l8 3v6c0 4.5-3.3 8-8 9-4.7-1-8-4.5-8-9V6l8-3zM8.5 12l2.5 2.5 4.5-5',
    stairs: 'M4 20v-3h4v-3h4v-3h4V8h4',
    print: 'M7 9V3h10v6M7 17H4v-7h16v7h-3M7 14h10v7H7z',
    flag: 'M5 21V4M5 5h11l-2 4 2 4H5',
    heart: 'M12 20s-7.5-4.6-9-9.2C2 7.6 4 5 6.8 5c1.8 0 3.2 1 5.2 3 2-2 3.4-3 5.2-3C20 5 22 7.6 21 10.8 19.5 15.4 12 20 12 20z',
    copy: 'M9 9h10v11H9zM5 15V4h10',
    edit: 'M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4',
    trash: 'M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3',
    refresh: 'M20 12a8 8 0 1 1-2.3-5.7M20 4v5h-5',
    lock: 'M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3',
    clock: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 7v5l3 2',
    trend: 'M3 17l6-6 4 4 8-8M15 7h6v6'
  };
  const icon = (n, cls = '') => `<svg class="${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${ICONS[n] || ICONS.info}"/></svg>`;

  /* Marca: Q aberto, escada que chega à abertura e seta de saída. Construção editável, não é vetorização da imagem. */
  const markSvg = (c = '#d9ee9b') => `<svg viewBox="0 0 32 32" fill="none" aria-hidden="true"><circle cx="14" cy="15" r="8.5" stroke="${c}" stroke-width="3.4" stroke-dasharray="45.4 8" stroke-linecap="round"/><path d="M8.6 19.6v-2.1h3v-2.5h3v-2.5h3v-2.2" stroke="${c}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" opacity=".9"/><path d="M19.6 22.4 26.4 15.6M22.6 15.6h3.8v3.8" stroke="${c}" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>`;

  const initials = n => esc(String(n).trim().split(/\s+/).slice(0, 2).map(w => w[0] || '').join('').toUpperCase());

  /* ── aviso ─────────────────────────────── */
  function toast(text, opt = {}) {
    const zone = $('#toast-zone'); if (!zone) return;
    const el = document.createElement('div'); el.className = 'toast';
    el.innerHTML = `<span>${esc(text)}</span>${opt.label ? `<button type="button">${esc(opt.label)}</button>` : ''}`;
    zone.appendChild(el);
    const done = () => el.remove();
    if (opt.label) el.querySelector('button').onclick = () => { opt.fn && opt.fn(); done(); };
    setTimeout(done, opt.label ? 8000 : 4200);
    while (zone.children.length > 3) zone.firstChild.remove();
  }

  /* ── diálogo ───────────────────────────── */
  function open(title, body, opt = {}) {
    const d = $('#modal');
    d.className = 'dlg' + (opt.wide ? ' wide' : '');
    d.setAttribute('aria-labelledby', 'dlg-title');
    d.innerHTML = `<div class="dlg-head"><h2 id="dlg-title">${esc(title)}</h2><button class="btn btn-ghost btn-icon" type="button" data-act="close" aria-label="Fechar">${icon('close')}</button></div><div class="dlg-body">${body}</div>`;
    if (!d.open) d.showModal();
    return d;
  }
  const close = () => { const d = $('#modal'); if (d.open) d.close(); };
  function confirm({ title, text, label = 'Confirmar', danger = false, backup = false, onYes }) {
    open(title, `<p>${esc(text)}</p>${backup ? `<div class="callout callout-soft">${icon('shield')}<div><b>Guarde uma cópia antes</b><p>Esta ação não tem como ser desfeita pelo app.</p><button class="btn btn-secondary btn-sm" type="button" data-act="export">${icon('download')}Baixar cópia agora</button></div></div>` : ''}<div class="dlg-foot"><button class="btn ${danger ? 'btn-danger' : 'btn-primary'}" id="yes" type="button">${esc(label)}</button><button class="btn btn-secondary" type="button" data-act="close">Cancelar</button></div>`);
    $('#yes').onclick = () => { close(); onYes(); };
  }

  /* ── gráficos calculados (sem imagens) ─── */
  const CHARTS = {};
  let chartSeq = 0;
  function niceMax(v) { if (v <= 0) return 1; const p = Math.pow(10, Math.floor(Math.log10(v))); const f = v / p; return (f <= 1 ? 1 : f <= 2 ? 2 : f <= 2.5 ? 2.5 : f <= 5 ? 5 : 10) * p; }
  function lineChart(series, opt = {}) {
    const id = 'c' + (++chartSeq), W = window.innerWidth < 760 ? 420 : 640, H = opt.height || (window.innerWidth < 760 ? 260 : 240), L = 56, R = 16, T = 14, B = 30;
    const n = Math.max(1, ...series.map(s => s.points.length - 1));
    const max = niceMax(Math.max(1, ...series.flatMap(s => s.points)));
    const x = i => L + (i / n) * (W - L - R), y = v => T + (1 - v / max) * (H - T - B);
    const grid = [0, 1, 2, 3, 4].map(i => { const v = max * (1 - i / 4); return `<line class="grid-line" x1="${L}" x2="${W - R}" y1="${y(v)}" y2="${y(v)}"/><text x="${L - 8}" y="${y(v) + 4}" text-anchor="end" class="money">${short(v)}</text>`; }).join('');
    const now = new Date();
    const xt = [0, .25, .5, .75, 1].map(f => Math.round(n * f)).filter((v, i, a) => a.indexOf(v) === i).map(i => `<text x="${x(i)}" y="${H - 8}" text-anchor="${i === 0 ? 'start' : i === n ? 'end' : 'middle'}">${i === 0 ? 'Hoje' : Mo.endLabel(i, now)}</text>`).join('');
    const paths = series.map((s, k) => {
      const d = s.points.map((v, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(' ');
      const area = k === 0 && !opt.noArea ? `<path d="${d} L${x(s.points.length - 1).toFixed(1)},${y(0)} L${x(0)},${y(0)} Z" fill="url(#g${id})"/>` : '';
      return `${area}<path d="${d}" fill="none" stroke="${s.color}" stroke-width="${k ? 2.2 : 3}" ${s.dash ? 'stroke-dasharray="6 6"' : ''} stroke-linejoin="round" stroke-linecap="round"/>`;
    }).join('');
    CHARTS[id] = { series, n, W, L, R, T, H, B, max, now };
    const rows = [...new Set([0, 1, 2, 3, 6, 9, 12, 18, 24, 36, 48, 60, n].filter(i => i <= n))].sort((a, b) => a - b);
    const table = `<details class="disclose"><summary>Ver os números do gráfico</summary><div><table class="table"><thead><tr><th>Período</th>${series.map(s => `<th class="r">${esc(s.name)}</th>`).join('')}</tr></thead><tbody>${rows.map(i => `<tr><td>${i === 0 ? 'Hoje' : Mo.endLabel(i, now)}</td>${series.map(s => `<td class="r">${s.points[i] === undefined ? '' : M(s.points[i])}</td>`).join('')}</tr>`).join('')}</tbody></table></div></details>`;
    return `<div class="stack"><div class="legend">${series.map(s => `<span><i style="background:${s.color};${s.dash ? 'opacity:.7' : ''}"></i>${esc(s.name)}</span>`).join('')}</div><div class="chart-wrap" data-chart="${id}" tabindex="0" role="group" aria-label="${esc(opt.label || 'Projeção do saldo ao longo dos meses')}. Use as setas para ler cada mês."><svg class="chart" viewBox="0 0 ${W} ${H}" role="img" aria-hidden="true"><defs><linearGradient id="g${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${series[0].color}" stop-opacity=".22"/><stop offset="1" stop-color="${series[0].color}" stop-opacity="0"/></linearGradient></defs>${grid}${xt}${paths}<line class="guide" x1="0" x2="0" y1="${T}" y2="${H - B}" stroke="currentColor" stroke-opacity=".35" opacity="0"/>${series.map(s => `<circle class="dot" r="5" fill="${s.color}" stroke="var(--surface)" stroke-width="2" opacity="0"/>`).join('')}</svg><div class="chart-tip" role="status"></div></div>${table}</div>`;
  }
  function bindCharts(scope = document) {
    $$('.chart-wrap', scope).forEach(w => {
      const c = CHARTS[w.dataset.chart]; if (!c || w._bound) return; w._bound = true;
      const svg = $('svg', w), tip = $('.chart-tip', w), guide = $('.guide', w), dots = $$('.dot', w);
      let cur = 0;
      const show = i => {
        i = Math.max(0, Math.min(c.n, i)); cur = i;
        const px = c.L + (i / c.n) * (c.W - c.L - c.R), r = svg.getBoundingClientRect(), sx = r.width / c.W;
        guide.setAttribute('x1', px); guide.setAttribute('x2', px); guide.setAttribute('opacity', 1);
        c.series.forEach((s, k) => { const v = s.points[Math.min(i, s.points.length - 1)]; dots[k].setAttribute('cx', px); dots[k].setAttribute('cy', c.T + (1 - v / c.max) * (c.H - c.T - c.B)); dots[k].setAttribute('opacity', i < s.points.length ? 1 : 0); });
        tip.innerHTML = `<b>${i === 0 ? 'Hoje' : Mo.endLabel(i, c.now) + ' · mês ' + i}</b>${c.series.map(s => `<span><em style="font-style:normal">${esc(s.name)}</em><strong class="money">${esc(money(s.points[Math.min(i, s.points.length - 1)]))}</strong></span>`).join('')}`;
        const tw = 170; let left = px * sx + 12; if (left + tw > r.width) left = px * sx - tw - 12; tip.style.transform = `translate(${Math.max(0, left)}px, 8px)`; tip.classList.add('on');
      };
      const hide = () => { tip.classList.remove('on'); guide.setAttribute('opacity', 0); dots.forEach(d => d.setAttribute('opacity', 0)); };
      w.addEventListener('pointermove', e => { const r = svg.getBoundingClientRect(); const px = (e.clientX - r.left) / r.width * c.W; show(Math.round((px - c.L) / (c.W - c.L - c.R) * c.n)); });
      w.addEventListener('pointerleave', hide);
      w.addEventListener('focus', () => show(cur)); w.addEventListener('blur', hide);
      w.addEventListener('keydown', e => { if (e.key === 'ArrowRight') { e.preventDefault(); show(cur + 1); } else if (e.key === 'ArrowLeft') { e.preventDefault(); show(cur - 1); } else if (e.key === 'Home') { e.preventDefault(); show(0); } else if (e.key === 'End') { e.preventDefault(); show(c.n); } });
    });
  }

  /* Para onde vai o dinheiro: parte de juros e parte de principal em cada mês. */
  function compChart(schedule, limit = 24) {
    const rows = schedule.slice(0, limit); if (!rows.length) return '';
    const W = window.innerWidth < 760 ? 420 : 640, H = window.innerWidth < 760 ? 240 : 230, L = 56, R = 8, T = 10, B = 28;
    const max = niceMax(Math.max(1, ...rows.map(r => r.paid)));
    const bw = (W - L - R) / rows.length, y = v => T + (1 - v / max) * (H - T - B), now = new Date();
    const bars = rows.map((r, i) => {
      const x = L + i * bw + bw * .14, w = bw * .72, hp = y(0) - y(r.principalPortion), hi = y(0) - y(r.interestPortion);
      return `<g><title>${Mo.endLabel(r.month, now)}: ${money(r.paid)} (principal ${money(r.principalPortion)}, juros ${money(r.interestPortion)})</title><rect x="${x.toFixed(1)}" y="${(y(0) - hp).toFixed(1)}" width="${w.toFixed(1)}" height="${Math.max(0, hp).toFixed(1)}" fill="var(--chart-1)" rx="2"/><rect x="${x.toFixed(1)}" y="${(y(0) - hp - hi).toFixed(1)}" width="${w.toFixed(1)}" height="${Math.max(0, hi).toFixed(1)}" fill="var(--chart-2)" rx="2"/></g>`;
    }).join('');
    const grid = [0, 1, 2, 3].map(i => { const v = max * (1 - i / 3); return `<line class="grid-line" x1="${L}" x2="${W - R}" y1="${y(v)}" y2="${y(v)}"/><text x="${L - 8}" y="${y(v) + 4}" text-anchor="end" class="money">${short(v)}</text>`; }).join('');
    return `<div class="stack"><div class="legend"><span><i style="background:var(--chart-1)"></i>Reduz a dívida</span><span><i style="background:var(--chart-2)"></i>Paga juros</span></div><svg class="chart" viewBox="0 0 ${W} ${H}" role="img" aria-label="Para onde vai o pagamento de cada mês: quanto reduz a dívida e quanto paga juros. Primeiros ${rows.length} meses.">${grid}${bars}<text x="${L}" y="${H - 8}">${Mo.endLabel(1, now)}</text><text x="${W - R}" y="${H - 8}" text-anchor="end">${Mo.endLabel(rows.length, now)}</text></svg></div>`;
  }

  function ring(p, size = 220) {
    const r = 46, c = 2 * Math.PI * r, v = Math.max(0, Math.min(100, p)), dash = Math.max(v > 0 ? 3 : 0, c * v / 100);
    return `<svg viewBox="0 0 120 120" width="${size}" height="${size}" role="img" aria-label="${num(v, 0)}% do total já pago"><circle cx="60" cy="60" r="${r}" fill="none" stroke="rgba(255,255,255,.12)" stroke-width="9"/><circle cx="60" cy="60" r="${r}" fill="none" stroke="#d9ee9b" stroke-width="9" stroke-linecap="round" stroke-dasharray="${dash} ${c}" transform="rotate(-90 60 60)"/></svg>`;
  }

  root.QuitaUI = { esc, $, $$, money, M, num, pct, short, icon, markSvg, initials, toast, open, close, confirm, lineChart, bindCharts, compChart, ring };
})(window);
