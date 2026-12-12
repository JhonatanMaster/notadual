package br.com.notadual.sefaz;

import java.nio.file.Path;

/**
 * Localiza a pasta de XSD oficiais do repositorio, informada pelo surefire.
 */
final class SchemasDeTeste {

    private SchemasDeTeste() {
    }

    static Path pasta() {
        return Path.of(System.getProperty("notadual.schemas.pasta", "../../schemas/PL_010h")).toAbsolutePath().normalize();
    }
}
