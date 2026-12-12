package br.com.notadual.app.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.List;

/**
 * Origens do frontend que podem chamar a API pelo navegador.
 *
 * Vem da variavel NOTADUAL_CORS_ORIGENS, separada por virgula. Vazia significa nenhuma origem, que e o
 * padrao seguro.
 *
 * @param origensPermitidas lista de origens exatas, com protocolo e sem barra no final
 */
@ConfigurationProperties("notadual.cors")
public record CorsPropriedades(List<String> origensPermitidas) {

    public CorsPropriedades {
        origensPermitidas = origensPermitidas == null ? List.of() : origensPermitidas.stream()
                .map(String::trim)
                .filter(origem -> !origem.isEmpty())
                .toList();
    }
}
