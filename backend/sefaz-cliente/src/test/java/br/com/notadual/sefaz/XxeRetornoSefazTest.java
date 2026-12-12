package br.com.notadual.sefaz;

import br.com.swconsultoria.nfe.schemas.TRetConsStatServ;
import br.com.swconsultoria.nfe.util.XmlNfeUtil;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.catchThrowable;

/**
 * O retorno da SEFAZ e lido pela java-nfe com JAXB. Um retorno adulterado no caminho, ou um servidor falso,
 * poderia tentar ler arquivos do servidor por entidade externa (XXE). Estes testes provam que nem a leitura
 * da biblioteca nem o parser endurecido usado nos testes de assinatura resolvem entidade externa.
 */
class XxeRetornoSefazTest {

    private static final String MARCA = "CONTEUDO-LOCAL-QUE-NAO-PODE-VAZAR";

    @TempDir
    Path pasta;

    @Test
    void leituraDoRetornoPelaJavaNfeNaoResolveEntidadeExterna() throws Exception {
        String xml = retornoComEntidadeExterna();

        // O JAXB 2.3 liga o processamento seguro do JAXP, que bloqueia o acesso externo e derruba a leitura
        Throwable erro = catchThrowable(() -> XmlNfeUtil.xmlToObject(xml, TRetConsStatServ.class));

        assertThat(erro).isNotNull();
        assertThat(mensagens(erro)).contains("accessExternalDTD").doesNotContain(MARCA);
    }

    @Test
    void parserEndurecidoRecusaDoctype() throws Exception {
        String xml = retornoComEntidadeExterna();

        assertThatThrownBy(() -> AssinaturaJavaNfeTest.ler(xml))
                .hasMessageContaining("DOCTYPE")
                .hasMessageNotContaining(MARCA);
    }

    private String retornoComEntidadeExterna() throws Exception {
        Path arquivo = Files.writeString(pasta.resolve("segredo.txt"), MARCA);
        return "<?xml version=\"1.0\"?>"
                + "<!DOCTYPE retConsStatServ [<!ENTITY xxe SYSTEM \"" + arquivo.toUri() + "\">]>"
                + "<retConsStatServ versao=\"4.00\" xmlns=\"http://www.portalfiscal.inf.br/nfe\">"
                + "<tpAmb>2</tpAmb><verAplic>X</verAplic><cStat>107</cStat><xMotivo>&xxe;</xMotivo>"
                + "<cUF>35</cUF><dhRecbto>2026-12-11T10:00:00-03:00</dhRecbto></retConsStatServ>";
    }

    private static String mensagens(Throwable erro) {
        StringBuilder texto = new StringBuilder();
        for (Throwable atual = erro; atual != null; atual = atual.getCause()) {
            texto.append(atual.getMessage()).append('\n');
        }
        return texto.toString();
    }
}
