import { Component, Input } from '@angular/core';

/** Ícones de traço do design system v3 (mesmos caminhos de app-v3/dist/js/ui.js). */
export const ICONS: Record<string, string> = {
    // Traços do Quita Mobile Design Kit (03-assets/icons, traço 1,8). Retângulos e círculos convertidos para caminho.
    home: 'M3 10.5 12 3l9 7.5V21h-6v-7H9v7H3z',
    debts: 'm12 3 9 5-9 5-9-5 9-5Zm-9 9 9 5 9-5M3 16l9 5 9-5',
    plan: 'M4 12a8 8 0 1 0 16 0a8 8 0 1 0 -16 0zM8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0zM12 12l9-9m-5 0h5v5',
    lab: 'M8 2h8a3 3 0 0 1 3 3v14a3 3 0 0 1 -3 3h-8a3 3 0 0 1 -3 -3v-14a3 3 0 0 1 3 -3zM8 6h8v4H8zM8 14h1m6 0h1m-8 4h1m6 0h1',
    negotiate: 'm2 10 5-5 4 2 3-2 8 7-5 5-2 2-7-3-6-6Zm5-5 4 2-3 4 2 2 4-3 6 5M7 15l3 3m3-2 3 3',
    calendar: 'M6 5h12a3 3 0 0 1 3 3v10a3 3 0 0 1 -3 3h-12a3 3 0 0 1 -3 -3v-10a3 3 0 0 1 3 -3zM7 3v5m10-5v5M3 10h18m-13 5h2m4 0h2',
    budget: 'M4 13h2a1 1 0 0 1 1 1v6a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1v-6a1 1 0 0 1 1 -1zM11 8h2a1 1 0 0 1 1 1v11a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1v-11a1 1 0 0 1 1 -1zM18 3h2a1 1 0 0 1 1 1v16a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1v-16a1 1 0 0 1 1 -1z',
    link: 'M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3A4 4 0 0 0 11 18.7l1-1',
    user: 'M8 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0zM4 21v-2a8 8 0 0 1 16 0v2',
    plus: 'M12 5v14M5 12h14',
    check: 'm5 12 4 4 10-10',
    alert: 'm12 3 10 18H2L12 3Zm0 6v5m0 3v.5',
    info: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 11v5.5M12 7.5v.5',
    eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7-10-7-10-7ZM9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0z',
    eyeOff: 'M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c6 0 10 7 10 7a17 17 0 0 1-3.2 4M6.5 6.8C3.8 8.6 2 12 2 12s4 7 10 7c1.6 0 3-.4 4.3-1M9.9 9.9a3 3 0 0 0 4.2 4.2',
    search: 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM20 20l-4-4',
    moon: 'M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z',
    sun: 'M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM12 2.5v2.5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3l1.8 1.8M16.9 16.9l1.8 1.8M5.3 18.7l1.8-1.8M16.9 7.1l1.8-1.8',
    download: 'M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5',
    upload: 'M12 16V4M7 9l5-5 5 5M4 16v5h16v-5',
    more: 'M5 3h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2h-3a2 2 0 0 1 -2 -2v-3a2 2 0 0 1 2 -2zM16 3h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2h-3a2 2 0 0 1 -2 -2v-3a2 2 0 0 1 2 -2zM5 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2h-3a2 2 0 0 1 -2 -2v-3a2 2 0 0 1 2 -2zM16 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1 -2 2h-3a2 2 0 0 1 -2 -2v-3a2 2 0 0 1 2 -2z',
    chevron: 'm9 5 7 7-7 7',
    back: 'm15 5-7 7 7 7',
    close: 'M6 6l12 12M18 6 6 18',
    spark: 'M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8zM19 16l.8 2.2L22 19l-2.2.8L19 22l-.8-2.2L16 19l2.2-.8z',
    shield: 'm12 3 8 3v6c0 5-4 8-8 10-4-2-8-5-8-10V6l8-3ZM8 12l3 3 5-6',
    stairs: 'M4 20v-3h4v-3h4v-3h4V8h4',
    print: 'M7 9V3h10v6M7 17H4v-7h16v7h-3M7 14h10v7H7z',
    flag: 'M5 21V4M5 5h11l-2 4 2 4H5',
    heart: 'M12 20s-7.5-4.6-9-9.2C2 7.6 4 5 6.8 5c1.8 0 3.2 1 5.2 3 2-2 3.4-3 5.2-3C20 5 22 7.6 21 10.8 19.5 15.4 12 20 12 20z',
    copy: 'M9 9h10v11H9zM5 15V4h10',
    edit: 'm4 16 12-12 4 4L8 20H4v-4ZM13 7l4 4',
    trash: 'M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3',
    refresh: 'M20 12a8 8 0 1 1-2.3-5.7M20 4v5h-5',
    lock: 'M7 10h10a3 3 0 0 1 3 3v6a3 3 0 0 1 -3 3h-10a3 3 0 0 1 -3 -3v-6a3 3 0 0 1 3 -3zM8 10V6a4 4 0 0 1 8 0v4m-4 5v3',
    clock: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 7v5l3 2',
    trend: 'M3 17l6-6 4 4 8-8M15 7h6v6',
    piggy: 'M4 11a8 8 0 0 1 8-7h3l3-2v4l3 2v6h-3l-2 5h-3v-3H8v3H5l-1-5H2v-3zM9 7h4M15.4 9a0.6 0.6 0 1 0 1.2 0a0.6 0.6 0 1 0 -1.2 0z',
    bell: 'M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9ZM10 21h4',
    wallet: 'M6 5h12a3 3 0 0 1 3 3v9a3 3 0 0 1 -3 3h-12a3 3 0 0 1 -3 -3v-9a3 3 0 0 1 3 -3zM21 10h-6a2.5 2.5 0 0 0 0 5h6M5 5l11-3v3',
    card: 'M5 4h14a3 3 0 0 1 3 3v10a3 3 0 0 1 -3 3h-14a3 3 0 0 1 -3 -3v-10a3 3 0 0 1 3 -3zM2 9h20M6 15h5',
    trophy: 'M8 3h8v7a4 4 0 0 1-8 0V3ZM8 5H4v3a4 4 0 0 0 4 4m8-7h4v3a4 4 0 0 1-4 4m-4 2v5m-5 2h10',
    settings: 'M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0zM12 2v3m0 14v3M2 12h3m14 0h3M5 5l2 2m10 10 2 2M19 5l-2 2M7 17l-2 2',
    ai: 'M9 6h6a5 5 0 0 1 5 5v4a5 5 0 0 1 -5 5h-6a5 5 0 0 1 -5 -5v-4a5 5 0 0 1 5 -5zM12 6V3M9 16h6M2 11v4m20-4v4M8 11a1 1 0 1 0 2 0a1 1 0 1 0 -2 0zM14 11a1 1 0 1 0 2 0a1 1 0 1 0 -2 0z',
    snow: 'M12 2v20M3 7l18 10M3 17 21 7M8 4l4 4 4-4m-8 16 4-4 4 4',
    avalanche: 'm2 20 8-15 5 9 3-5 4 11H2Zm5-9 3 2 3-2',
    home2: 'm2 10 10-8 10 8M5 9v12h14V9m-10 12v-7h6v7',
    bolt: 'm14 2-10 12h7l-1 8 10-12h-7l1-8Z',
    plane: 'm2 12 8-2 6-7 3 1-3 7 6 4-1 2-7-2-4 6-2-1 1-7-7 1z',
    car: 'm4 10 2-6h12l2 6M3 10h18v8H3v-8Zm2 8v3m14-3v3M6 14h2m8 0h2',
    school: 'm2 8 10-5 10 5-10 5L2 8Zm4 3v6l6 4 6-4v-6m4-3v9',
    target: 'M4 12a8 8 0 1 0 16 0a8 8 0 1 0 -16 0zM8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0zM12 12l9-9m-5 0h5v5',
    bulb: 'M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 10.9c.6.5 1 1.2 1 2V16h5v-.1c0-.8.4-1.5 1-2A6 6 0 0 0 12 3z'
  };

@Component({
  selector: 'q-icon',
  standalone: true,
  host: { style: 'display:contents' },
  template: `<svg [attr.class]="cls || null" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path [attr.d]="path"></path></svg>`
})
export class IconComponent {
  @Input({ required: true }) name = 'info';
  @Input() cls = '';
  get path(): string { return ICONS[this.name] ?? ICONS['info']; }
}

/** Marca do Quita Mobile Design Kit (03-assets/brand/quita-app-icon.svg): Q verde com moeda e seta douradas. */
let markSeq = 0;
@Component({
  selector: 'q-mark',
  standalone: true,
  host: { style: 'display:contents' },
  template: `<svg viewBox="0 0 1024 1024" aria-hidden="true" focusable="false"><defs><linearGradient [attr.id]="id + 'g'" x2="0.8" y2="1"><stop stop-color="#32F69A"/><stop offset="1" stop-color="#009853"/></linearGradient><linearGradient [attr.id]="id + 'y'" x2="0.2" y2="1"><stop stop-color="#FFF171"/><stop offset="1" stop-color="#ECA900"/></linearGradient></defs><path d="M731 416a255 255 0 1 0-108 313" [attr.stroke]="'url(#' + id + 'g)'" stroke-width="115" fill="none" stroke-linecap="round"/><path d="M337 694h100v-78h100v-78h100v-78h100v200H337Z" fill="#0E5F3C" opacity=".65"/><g [attr.fill]="'url(#' + id + 'y)'" stroke="#AD7400" stroke-width="7"><path d="M420 581v81c0 35 46 52 104 52s104-17 104-52v-81Z"/><ellipse cx="524" cy="581" rx="104" ry="38"/><ellipse cx="524" cy="625" rx="104" ry="37" fill="none"/></g><path d="M335 722q235 45 410-189l-63-24 156-72-17 172-42-45Q631 816 335 758Z" [attr.fill]="'url(#' + id + 'y)'"/></svg>`
})
export class MarkComponent { readonly id = 'qm' + (++markSeq); }
