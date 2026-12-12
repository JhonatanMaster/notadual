package br.com.notadual.app.diagnostico;

import br.com.notadual.app.config.SefazPropriedades;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * O ApplicationContextRunner cria o bean sem executar o ApplicationRunner, entao nada chama a SEFAZ nem
 * encerra a JVM. Garante que o Spring consegue montar o runner quando a propriedade liga o diagnostico.
 */
class ConsultaStatusSefazRunnerContextoTest {

    private final ApplicationContextRunner contexto = new ApplicationContextRunner()
            .withBean(SefazPropriedades.class, () -> new SefazPropriedades("../../schemas/PL_010h"))
            .withUserConfiguration(ConsultaStatusSefazRunner.class);

    @Test
    void criaORunnerSoComAPropriedadeLigada() {
        contexto.withPropertyValues("notadual.diagnostico.status-sefaz=true")
                .run(ctx -> assertThat(ctx).hasNotFailed().hasSingleBean(ConsultaStatusSefazRunner.class));
    }

    @Test
    void naoCriaORunnerSemAPropriedade() {
        contexto.run(ctx -> assertThat(ctx).hasNotFailed().doesNotHaveBean(ConsultaStatusSefazRunner.class));
        contexto.withPropertyValues("notadual.diagnostico.status-sefaz=false")
                .run(ctx -> assertThat(ctx).doesNotHaveBean(ConsultaStatusSefazRunner.class));
    }
}
