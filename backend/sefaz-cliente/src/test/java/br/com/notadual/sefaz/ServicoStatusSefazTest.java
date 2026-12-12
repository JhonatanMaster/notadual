package br.com.notadual.sefaz;

import br.com.swconsultoria.nfe.dom.ConfiguracoesNfe;
import br.com.swconsultoria.nfe.dom.enuns.AmbienteEnum;
import br.com.swconsultoria.nfe.dom.enuns.EstadosEnum;
import br.com.swconsultoria.nfe.exception.NfeException;
import br.com.swconsultoria.nfe.schemas.TRetConsStatServ;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;
import java.time.Duration;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.List;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ServicoStatusSefazTest {

    @TempDir
    static Path pasta;

    private static CertificadoA1 certificado;
    private final ConfiguracaoSefazFactory fabrica = new ConfiguracaoSefazFactory(SchemasDeTeste.pasta());

    @BeforeAll
    static void abrirCertificado() throws Exception {
        CertificadoDeTeste gerado = CertificadoDeTeste.gerar(pasta);
        certificado = CertificadoA1.carregar(gerado.pfx(), gerado.senha());
    }

    @Test
    void devolveCStatXMotivoETempoDeResposta() {
        AtomicReference<ConfiguracoesNfe> recebida = new AtomicReference<>();
        Deque<Long> relogio = new ArrayDeque<>(List.of(1_000_000_000L, 1_250_000_000L));
        ServicoStatusSefaz servico = new ServicoStatusSefaz(fabrica, certificado, configuracao -> {
            recebida.set(configuracao);
            return retorno("107", "Servico em Operacao");
        }, relogio::removeFirst);

        StatusSefaz status = servico.consultarStatusServico("rs");

        assertThat(status.uf()).isEqualTo("RS");
        assertThat(status.ambiente()).isEqualTo(AmbienteSefaz.HOMOLOGACAO);
        assertThat(status.cStat()).isEqualTo("107");
        assertThat(status.xMotivo()).isEqualTo("Servico em Operacao");
        assertThat(status.tempoResposta()).isEqualTo(Duration.ofMillis(250));
        assertThat(status.emOperacao()).isTrue();
        assertThat(recebida.get().getEstado()).isEqualTo(EstadosEnum.RS);
        assertThat(recebida.get().getAmbiente()).isEqualTo(AmbienteEnum.HOMOLOGACAO);
    }

    @Test
    void servicoParalisadoNaoEstaEmOperacao() {
        ServicoStatusSefaz servico = new ServicoStatusSefaz(fabrica, certificado,
                configuracao -> retorno("108", "Servico Paralisado Momentaneamente"), System::nanoTime);

        assertThat(servico.consultarStatusServico("SP").emOperacao()).isFalse();
    }

    @Test
    void falhaDaBibliotecaViraSefazClienteException() {
        ServicoStatusSefaz servico = new ServicoStatusSefaz(fabrica, certificado, configuracao -> {
            throw new NfeException("Connection timed out");
        }, System::nanoTime);

        assertThatThrownBy(() -> servico.consultarStatusServico("SP"))
                .isInstanceOf(SefazClienteException.class)
                .hasMessageContaining("SP")
                .hasMessageContaining("Connection timed out");
    }

    @Test
    void retornoVazioViraSefazClienteException() {
        ServicoStatusSefaz servico = new ServicoStatusSefaz(fabrica, certificado, configuracao -> null, System::nanoTime);

        assertThatThrownBy(() -> servico.consultarStatusServico("SP")).isInstanceOf(SefazClienteException.class);
    }

    @Test
    void erroInesperadoDaBibliotecaViraSefazClienteExceptionSemDetalhes() {
        ServicoStatusSefaz servico = new ServicoStatusSefaz(fabrica, certificado, configuracao -> {
            throw new IllegalStateException("keystore /segredo/cliente.pfx senha xyz");
        }, System::nanoTime);

        assertThatThrownBy(() -> servico.consultarStatusServico("SP"))
                .isInstanceOf(SefazClienteException.class)
                .hasMessageContaining("SP")
                .hasMessageContaining("IllegalStateException")
                .hasMessageNotContaining("segredo")
                .hasMessageNotContaining("xyz");
    }

    @Test
    void retornoDeProducaoViraErro() {
        ServicoStatusSefaz servico = new ServicoStatusSefaz(fabrica, certificado, configuracao -> {
            TRetConsStatServ retorno = retorno("107", "Servico em Operacao");
            retorno.setTpAmb(AmbienteSefaz.PRODUCAO.tpAmb());
            return retorno;
        }, System::nanoTime);

        assertThatThrownBy(() -> servico.consultarStatusServico("SP"))
                .isInstanceOf(SefazClienteException.class)
                .hasMessageContaining("tpAmb 1");
    }

    @Test
    void configuracaoTrocadaParaProducaoDepoisDeCriadaERecusadaSemRede() {
        ConfiguracoesNfe configuracao = fabrica.criar(certificado, "SP", AmbienteSefaz.HOMOLOGACAO);
        configuracao.setAmbiente(AmbienteEnum.PRODUCAO);
        AtomicBoolean chamouARede = new AtomicBoolean();

        assertThatThrownBy(() -> ServicoStatusSefaz.chamarEmHomologacao(c -> {
            chamouARede.set(true);
            return retorno("107", "Servico em Operacao");
        }, configuracao)).isInstanceOf(AmbienteNaoPermitidoException.class);
        assertThat(chamouARede).isFalse();
    }

    private static TRetConsStatServ retorno(String cStat, String xMotivo) {
        TRetConsStatServ retorno = new TRetConsStatServ();
        retorno.setTpAmb(AmbienteSefaz.HOMOLOGACAO.tpAmb());
        retorno.setCStat(cStat);
        retorno.setXMotivo(xMotivo);
        return retorno;
    }
}
