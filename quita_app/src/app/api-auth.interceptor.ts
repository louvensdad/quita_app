import { HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { OidcAuthService } from './oidc-auth.service';

export const apiAuthInterceptor: HttpInterceptorFn = (request, next) => {
  const token = inject(OidcAuthService).token();
  if (!request.url.startsWith('/api/') || !token) return next(request);
  return next(request.clone({ setHeaders: { Authorization: `Bearer ${token}` } }));
};
