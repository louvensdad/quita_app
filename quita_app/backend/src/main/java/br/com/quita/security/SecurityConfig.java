package br.com.quita.security;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.Customizer;
import org.springframework.security.web.context.SecurityContextHolderFilter;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import br.com.quita.errors.ApiErrorWriter;
import br.com.quita.errors.CorrelationIdFilter;

@Configuration
public class SecurityConfig {
    @Bean
    FilterRegistrationBean<CorrelationIdFilter> correlationFilterRegistration(CorrelationIdFilter filter) {
        FilterRegistrationBean<CorrelationIdFilter> registration = new FilterRegistrationBean<>(filter);
        registration.setEnabled(false);
        return registration;
    }

    @Bean
    SecurityFilterChain apiSecurity(HttpSecurity http, ApiErrorWriter errors, CorrelationIdFilter correlation) throws Exception {
        return http.csrf(csrf -> csrf.disable())
            .authorizeHttpRequests(auth -> auth.requestMatchers("/actuator/health").permitAll().requestMatchers(org.springframework.http.HttpMethod.POST, "/api/v1/webhooks/*").permitAll().anyRequest().authenticated())
            .oauth2ResourceServer(oauth -> oauth.jwt(Customizer.withDefaults()))
            .exceptionHandling(ex -> ex.authenticationEntryPoint(errors::unauthorized).accessDeniedHandler(errors::forbidden))
            .addFilterBefore(correlation, SecurityContextHolderFilter.class)
            .build();
    }
}
