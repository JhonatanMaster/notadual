package br.com.notadual.app.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Configuracao da comunicacao com a SEFAZ.
 *
 * @param pastaSchemas pasta dos XSD oficiais em uso, vinda de NOTADUAL_SCHEMAS_PASTA
 */
@ConfigurationProperties("notadual.sefaz")
public record SefazPropriedades(String pastaSchemas) {
}
