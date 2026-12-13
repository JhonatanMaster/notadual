package br.com.notadual.sefaz;

import br.com.swconsultoria.certificado.CertificadoService;
import br.com.swconsultoria.nfe.dom.ConfiguracoesNfe;
import br.com.swconsultoria.nfe.dom.enuns.AmbienteEnum;
import br.com.swconsultoria.nfe.dom.enuns.DocumentoEnum;
import br.com.swconsultoria.nfe.dom.enuns.EstadosEnum;
import br.com.swconsultoria.nfe.dom.enuns.ServicosEnum;
import br.com.swconsultoria.nfe.schemas.TConsStatServ;
import br.com.swconsultoria.nfe.schemas.TRetConsStatServ;
import br.com.swconsultoria.nfe.util.StubUtil;
import br.com.swconsultoria.nfe.util.WebServiceUtil;
import br.com.swconsultoria.nfe.util.XmlNfeUtil;
import br.com.swconsultoria.nfe.wsdl.NFeStatusServico4.NFeStatusServico4Stub;
import org.apache.axis2.transport.http.HTTPConstants;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Arrays;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ConfiguracaoSefazFactoryTest {

    @TempDir
    static Path pasta;

    private static CertificadoDeTeste certificado;
    private final ConfiguracaoSefazFactory fabrica = new ConfiguracaoSefazFactory(SchemasDeTeste.pasta());

    @BeforeAll
    static void gerarCertificado() throws Exception {
        certificado = CertificadoDeTeste.gerar(pasta);
    }

    @Test
    void montaConfiguracaoDeHomologacaoEZeraASenha() {
        char[] senha = certificado.senha();

        ConfiguracoesNfe configuracao = fabrica.criar(certificado.pfx(), senha, " sp ", AmbienteSefaz.HOMOLOGACAO);

        assertThat(configuracao.getEstado()).isEqualTo(EstadosEnum.SP);
        assertThat(configuracao.getAmbiente()).isEqualTo(AmbienteEnum.HOMOLOGACAO);
        assertThat(configuracao.getPastaSchemas()).isEqualTo(SchemasDeTeste.pasta().toString());
        assertThat(configuracao.getTimeout()).isEqualTo(30_000);
        assertThat(configuracao.getCertificado().isModoMultithreading()).isTrue();
        assertThat(senha).containsOnly('\0');
    }

    @Test
    void recusaProducaoSemAbrirOCertificadoEZeraASenha() {
        char[] senha = certificado.senha();

        assertThatThrownBy(() -> fabrica.criar(certificado.pfx(), senha, "SP", AmbienteSefaz.PRODUCAO))
                .isInstanceOf(AmbienteNaoPermitidoException.class)
                .hasMessageContaining("homologacao");
        assertThat(senha).containsOnly('\0');
    }

    @Test
    void recusaProducaoComCertificadoJaAberto() {
        CertificadoA1 aberto = CertificadoA1.carregar(certificado.pfx(), certificado.senha());

        assertThatThrownBy(() -> fabrica.criar(aberto, "SP", AmbienteSefaz.PRODUCAO))
                .isInstanceOf(AmbienteNaoPermitidoException.class);
    }

    @Test
    void senhaErradaNaoApareceNaMensagemEEZerada() {
        char[] senhaErrada = "senha-incorreta-123".toCharArray();

        assertThatThrownBy(() -> fabrica.criar(certificado.pfx(), senhaErrada, "SP", AmbienteSefaz.HOMOLOGACAO))
                .isInstanceOf(SefazClienteException.class)
                .hasMessageNotContaining("senha-incorreta-123");
        assertThat(senhaErrada).containsOnly('\0');
    }

    @Test
    void recusaUfInvalida() {
        CertificadoA1 aberto = CertificadoA1.carregar(certificado.pfx(), certificado.senha());

        assertThatThrownBy(() -> fabrica.criar(aberto, "XX", AmbienteSefaz.HOMOLOGACAO))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("UF invalida");
        assertThatThrownBy(() -> fabrica.criar(aberto, " ", AmbienteSefaz.HOMOLOGACAO))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void recusaPastaDeSchemasInexistente() {
        assertThatThrownBy(() -> new ConfiguracaoSefazFactory(pasta.resolve("nao-existe")))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void certificadoExpoeSoTitularEValidade() {
        CertificadoA1 aberto = CertificadoA1.carregar(certificado.pfx(), certificado.senha());

        assertThat(aberto.titular()).isEqualTo(CertificadoDeTeste.TITULAR);
        assertThat(aberto.validade()).isEqualTo(certificado.x509().getNotAfter().toInstant());
        assertThat(aberto.vencidoEm(Instant.now())).isFalse();
        assertThat(aberto.vencidoEm(Instant.now().plus(3, ChronoUnit.DAYS))).isTrue();
        assertThat(aberto.toString()).doesNotContain(new String(certificado.senha()));
    }

    @Test
    void certificadoContinuaUtilizavelDepoisDeZerarOPfxDeQuemChamou() throws Exception {
        byte[] pfx = certificado.pfx();
        CertificadoA1 aberto = CertificadoA1.carregar(pfx, certificado.senha());

        // O diagnostico zera o array logo depois de abrir, e a java-certificado rele o PFX ao conectar
        Arrays.fill(pfx, (byte) 0);

        assertThat(CertificadoService.getKeyStore(aberto.certificado())).isNotNull();
    }

    /**
     * Sem rede, prova as tres pecas da java-nfe que a consulta de status usa no Java 21 com o
     * Spring Boot 4 no classpath. O JAXB javax monta e le o XML, o arquivo de URLs resolve o
     * webservice de homologacao e o axis2 monta o stub com o cliente HTTPS do certificado.
     */
    @Test
    void montaAChamadaDeStatusSemAcessarARede() throws Exception {
        ConfiguracoesNfe configuracao = fabrica.criar(certificado.pfx(), certificado.senha(), "SP", AmbienteSefaz.HOMOLOGACAO);

        TConsStatServ consulta = new TConsStatServ();
        consulta.setTpAmb(configuracao.getAmbiente().getCodigo());
        consulta.setCUF(configuracao.getEstado().getCodigoUF());
        consulta.setVersao("4.00");
        consulta.setXServ("STATUS");
        String xml = XmlNfeUtil.objectToXml(consulta);
        assertThat(xml).contains("<tpAmb>2</tpAmb>").contains("<cUF>35</cUF>").contains("<xServ>STATUS</xServ>");

        String url = WebServiceUtil.getUrl(configuracao, DocumentoEnum.NFE, ServicosEnum.STATUS_SERVICO);
        assertThat(url).startsWith("https://homologacao.nfe.fazenda.sp.gov.br/");

        NFeStatusServico4Stub stub = new NFeStatusServico4Stub(url);
        StubUtil.configuraHttpClient(stub, configuracao, url);
        assertThat(stub._getServiceClient().getOptions().getProperty(HTTPConstants.CACHED_HTTP_CLIENT)).isNotNull();

        String retornoXml = "<retConsStatServ versao=\"4.00\" xmlns=\"http://www.portalfiscal.inf.br/nfe\">"
                + "<tpAmb>2</tpAmb><verAplic>TESTE</verAplic><cStat>107</cStat>"
                + "<xMotivo>Servico em Operacao</xMotivo><cUF>35</cUF>"
                + "<dhRecbto>2026-12-11T10:00:00-03:00</dhRecbto><tMed>1</tMed></retConsStatServ>";
        TRetConsStatServ retorno = XmlNfeUtil.xmlToObject(retornoXml, TRetConsStatServ.class);
        assertThat(retorno.getCStat()).isEqualTo("107");
        assertThat(retorno.getXMotivo()).isEqualTo("Servico em Operacao");
    }
}
