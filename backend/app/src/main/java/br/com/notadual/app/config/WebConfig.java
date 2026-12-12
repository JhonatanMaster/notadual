package br.com.notadual.app.config;

import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;
import org.springframework.web.servlet.config.annotation.CorsRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * CORS restrito as origens configuradas e filtro de cabecalhos de seguranca.
 */
@Configuration
public class WebConfig implements WebMvcConfigurer {

    /** Header com o ambiente escolhido na rota do frontend. O servidor confere, mas nunca obedece sozinho. */
    public static final String HEADER_AMBIENTE = "X-NotaDual-Ambiente";

    private final CorsPropriedades cors;

    public WebConfig(CorsPropriedades cors) {
        this.cors = cors;
    }

    @Override
    public void addCorsMappings(CorsRegistry registry) {
        if (cors.origensPermitidas().isEmpty()) {
            return;
        }
        registry.addMapping("/**")
                .allowedOrigins(cors.origensPermitidas().toArray(String[]::new))
                .allowedMethods("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS")
                .allowedHeaders("Authorization", "Content-Type", "Idempotency-Key", HEADER_AMBIENTE)
                .allowCredentials(false)
                .maxAge(600);
    }

    @Bean
    FilterRegistrationBean<CabecalhosSegurancaFilter> cabecalhosSeguranca() {
        FilterRegistrationBean<CabecalhosSegurancaFilter> registro = new FilterRegistrationBean<>(new CabecalhosSegurancaFilter());
        registro.setOrder(Ordered.HIGHEST_PRECEDENCE);
        return registro;
    }
}
