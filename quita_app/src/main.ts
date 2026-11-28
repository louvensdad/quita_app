import { bootstrapApplication } from '@angular/platform-browser';
import { provideHttpClient, withInterceptors } from '@angular/common/http';
import { DEFAULT_CURRENCY_CODE, LOCALE_ID, inject, provideAppInitializer } from '@angular/core';
import { registerLocaleData } from '@angular/common';
import localePt from '@angular/common/locales/pt';
import { AppComponent } from './app/app.component';
import { apiAuthInterceptor } from './app/api-auth.interceptor';
import { OidcAuthService } from './app/oidc-auth.service';

// Moeda e datas no formato brasileiro (R$ 1.234,56).
registerLocaleData(localePt, 'pt-BR');

bootstrapApplication(AppComponent, {
  providers: [
    { provide: LOCALE_ID, useValue: 'pt-BR' },
    { provide: DEFAULT_CURRENCY_CODE, useValue: 'BRL' },
    provideHttpClient(withInterceptors([apiAuthInterceptor])),
    provideAppInitializer(() => inject(OidcAuthService).initialize())
  ]
}).catch(error => console.error(error));

// Uso offline: o service worker guarda só os arquivos do app, nunca respostas da API.
if ('serviceWorker' in navigator && window.isSecureContext) {
  window.addEventListener('load', () => navigator.serviceWorker.register('/sw.js').catch(() => undefined));
}
