package br.com.notadual.app.diagnostico;

import br.com.notadual.app.config.SefazPropriedades;
import br.com.notadual.sefaz.CertificadoA1;
import br.com.notadual.sefaz.CertificadoDeTeste;
import br.com.notadual.sefaz.ConfiguracaoSefazFactory;
import br.com.notadual.sefaz.ServicoStatusSefaz;
import br.com.notadual.sefaz.ServicoStatusSefazDeTeste;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;

@ExtendWith(OutputCaptureExtension.class)
class ConsultaStatusSefazRunnerTest {

    /** O surefire roda na pasta do modulo app, dois niveis abaixo da raiz do repositorio. */
    private static final SefazPropriedades PROPRIEDADES = new SefazPropriedades("../../schemas/PL_010h");

    @TempDir
    static Path pasta;

    private static CertificadoDeTeste certificado;
    private static Path arquivoPfx;

    @BeforeAll
    static void gerarCertificado() throws Exception {
        certificado = CertificadoDeTeste.gerar(pasta);
        arquivoPfx = Files.write(pasta.resolve("cliente-ficticio.pfx"), certificado.pfx());
    }

    @Test
    void imprimeTitularValidadeCStatELatenciaSemSenhaNemCaminho(CapturedOutput saida) {
        String senha = new String(certificado.senha());
        ConsultaStatusSefazRunner runner = runner(variaveis(arquivoPfx.toString(), senha, "SP"), "107", "Servico em Operacao");

        assertThat(runner.executar()).isEqualTo(ConsultaStatusSefazRunner.SAIDA_EM_OPERACAO);

        assertThat(saida.getOut())
                .contains("titular=" + CertificadoDeTeste.TITULAR)
                .contains("cStat=107")
                .contains("xMotivo=Servico em Operacao")
                .contains("latencia=180ms")
                .doesNotContain(senha)
                .doesNotContain("cliente-ficticio");
    }

    @Test
    void outroCStatDevolveSaidaUm() {
        ConsultaStatusSefazRunner runner = runner(variaveis(arquivoPfx.toString(), new String(certificado.senha()), "SP"),
                "108", "Servico Paralisado Momentaneamente");

        assertThat(runner.executar()).isEqualTo(ConsultaStatusSefazRunner.SAIDA_FORA_DE_OPERACAO);
    }

    @Test
    void faltandoVariavelDevolveSaidaDois(CapturedOutput saida) {
        ConsultaStatusSefazRunner runner = runner(variaveis(arquivoPfx.toString(), null, "SP"), "107", "ok");

        assertThat(runner.executar()).isEqualTo(ConsultaStatusSefazRunner.SAIDA_CONFIGURACAO_INVALIDA);
        assertThat(saida.getOut()).contains("NOTADUAL_CERT_SENHA");
    }

    @Test
    void arquivoInexistenteNaoVazaOCaminho(CapturedOutput saida) {
        ConsultaStatusSefazRunner runner = runner(
                variaveis(pasta.resolve("empresa-secreta.pfx").toString(), "x", "SP"), "107", "ok");

        assertThat(runner.executar()).isEqualTo(ConsultaStatusSefazRunner.SAIDA_CONFIGURACAO_INVALIDA);
        assertThat(saida.getOut()).doesNotContain("empresa-secreta");
    }

    @Test
    void senhaErradaNaoApareceNoLog(CapturedOutput saida) {
        ConsultaStatusSefazRunner runner = runner(variaveis(arquivoPfx.toString(), "senha-errada-987", "SP"), "107", "ok");

        assertThat(runner.executar()).isEqualTo(ConsultaStatusSefazRunner.SAIDA_CONFIGURACAO_INVALIDA);
        assertThat(saida.getOut()).doesNotContain("senha-errada-987");
    }

    @Test
    void pfxInvalidoDevolveSaidaDois() throws Exception {
        Path invalido = Files.write(pasta.resolve("invalido.pfx"), new byte[] {1, 2, 3, 4});
        ConsultaStatusSefazRunner runner = runner(variaveis(invalido.toString(), "x", "SP"), "107", "ok");

        assertThat(runner.executar()).isEqualTo(ConsultaStatusSefazRunner.SAIDA_CONFIGURACAO_INVALIDA);
    }

    @Test
    void runEncerraComOCodigoDaConsulta() {
        AtomicInteger codigo = new AtomicInteger(-1);
        ConsultaStatusSefazRunner runner = new ConsultaStatusSefazRunner(PROPRIEDADES,
                variaveis(arquivoPfx.toString(), new String(certificado.senha()), "SP")::get,
                (fabrica, cert) -> ServicoStatusSefazDeTeste.comResposta(fabrica, cert, "107", "ok", Duration.ZERO),
                codigo::set);

        runner.run(null);

        assertThat(codigo.get()).isZero();
    }

    private static ConsultaStatusSefazRunner runner(Map<String, String> variaveis, String cStat, String xMotivo) {
        return new ConsultaStatusSefazRunner(PROPRIEDADES, variaveis::get,
                (fabrica, cert) -> servico(fabrica, cert, cStat, xMotivo),
                codigo -> {
                });
    }

    private static ServicoStatusSefaz servico(ConfiguracaoSefazFactory fabrica,
                                              CertificadoA1 cert, String cStat, String xMotivo) {
        return ServicoStatusSefazDeTeste.comResposta(fabrica, cert, cStat, xMotivo, Duration.ofMillis(180));
    }

    private static Map<String, String> variaveis(String arquivo, String senha, String uf) {
        Map<String, String> mapa = new HashMap<>();
        mapa.put("NOTADUAL_CERT_ARQUIVO", arquivo);
        mapa.put("NOTADUAL_CERT_SENHA", senha);
        mapa.put("NOTADUAL_UF", uf);
        return mapa;
    }
}
