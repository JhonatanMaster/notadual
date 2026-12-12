package br.com.notadual.sefaz;

import br.com.swconsultoria.nfe.Assinar;
import br.com.swconsultoria.nfe.dom.ConfiguracoesNfe;
import br.com.swconsultoria.nfe.dom.enuns.AssinaturaEnum;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.xml.sax.InputSource;

import javax.xml.XMLConstants;
import javax.xml.crypto.dsig.CanonicalizationMethod;
import javax.xml.crypto.dsig.DigestMethod;
import javax.xml.crypto.dsig.Reference;
import javax.xml.crypto.dsig.SignatureMethod;
import javax.xml.crypto.dsig.Transform;
import javax.xml.crypto.dsig.XMLSignature;
import javax.xml.crypto.dsig.XMLSignatureFactory;
import javax.xml.crypto.dsig.dom.DOMValidateContext;
import javax.xml.crypto.dsig.keyinfo.X509Data;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.transform.dom.DOMSource;
import javax.xml.validation.SchemaFactory;
import javax.xml.validation.Validator;
import java.io.StringReader;
import java.nio.file.Path;
import java.security.cert.X509Certificate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Prova que a assinatura da java-nfe roda no Java 21 com o Spring Boot 4 no classpath.
 *
 * O evento de cancelamento e assinado pela classe da biblioteca com um certificado autoassinado e
 * conferido aqui com a API padrao do JDK, sem a biblioteca. A assinatura e enveloped, com C14N inclusiva
 * e RSA SHA1, que e o que o leiaute da SEFAZ exige. O XML assinado ainda passa no XSD oficial do
 * PL_010h, que inclui o schema de assinatura da SEFAZ.
 */
class AssinaturaJavaNfeTest {

    private static final String CHAVE = "35261200000000000000550010000000011000000010";
    private static final String ID_EVENTO = "ID110111" + CHAVE + "01";

    private static final String EVENTO_CANCELAMENTO =
            "<envEvento versao=\"1.00\" xmlns=\"http://www.portalfiscal.inf.br/nfe\">"
                    + "<idLote>1</idLote>"
                    + "<evento versao=\"1.00\">"
                    + "<infEvento Id=\"" + ID_EVENTO + "\">"
                    + "<cOrgao>35</cOrgao><tpAmb>2</tpAmb><CNPJ>00000000000000</CNPJ>"
                    + "<chNFe>" + CHAVE + "</chNFe>"
                    + "<dhEvento>2026-12-11T10:00:00-03:00</dhEvento>"
                    + "<tpEvento>110111</tpEvento><nSeqEvento>1</nSeqEvento><verEvento>1.00</verEvento>"
                    + "<detEvento versao=\"1.00\"><descEvento>Cancelamento</descEvento>"
                    + "<nProt>135260000000001</nProt><xJust>Teste de assinatura sem valor fiscal</xJust></detEvento>"
                    + "</infEvento></evento></envEvento>";

    @TempDir
    static Path pasta;

    private static CertificadoDeTeste certificado;
    private static String assinado;

    @BeforeAll
    static void assinar() throws Exception {
        certificado = CertificadoDeTeste.gerar(pasta);
        ConfiguracoesNfe configuracao = new ConfiguracaoSefazFactory(SchemasDeTeste.pasta())
                .criar(certificado.pfx(), certificado.senha(), "SP", AmbienteSefaz.HOMOLOGACAO);
        assinado = Assinar.assinaNfe(configuracao, EVENTO_CANCELAMENTO, AssinaturaEnum.EVENTO);
    }

    @Test
    void assinaturaEnvelopedComC14NERsaSha1() throws Exception {
        Document documento = ler(assinado);
        XMLSignature assinatura = unmarshal(documento);

        assertThat(assinatura.getSignedInfo().getCanonicalizationMethod().getAlgorithm())
                .isEqualTo(CanonicalizationMethod.INCLUSIVE);
        assertThat(assinatura.getSignedInfo().getSignatureMethod().getAlgorithm()).isEqualTo(SignatureMethod.RSA_SHA1);

        List<?> referencias = assinatura.getSignedInfo().getReferences();
        assertThat(referencias).hasSize(1);
        Reference referencia = (Reference) referencias.get(0);
        assertThat(referencia.getURI()).isEqualTo("#" + ID_EVENTO);
        assertThat(referencia.getDigestMethod().getAlgorithm()).isEqualTo(DigestMethod.SHA1);
        assertThat(referencia.getTransforms()).extracting(t -> ((Transform) t).getAlgorithm())
                .containsExactly(Transform.ENVELOPED, CanonicalizationMethod.INCLUSIVE);

        Element signature = (Element) documento.getElementsByTagNameNS(XMLSignature.XMLNS, "Signature").item(0);
        assertThat(signature.getParentNode().getLocalName()).isEqualTo("evento");
    }

    @Test
    void assinaturaConfereComAChavePublicaDoCertificado() throws Exception {
        Document documento = ler(assinado);
        XMLSignature assinatura = unmarshal(documento);

        X509Certificate noXml = certificadoDoKeyInfo(assinatura);
        assertThat(noXml).isEqualTo(certificado.x509());

        assertThat(validar(documento, noXml)).isTrue();
    }

    @Test
    void alterarOConteudoInvalidaAAssinatura() throws Exception {
        Document documento = ler(assinado.replace("Teste de assinatura sem valor fiscal", "Texto alterado depois de assinar"));

        assertThat(validar(documento, certificado.x509())).isFalse();
    }

    @Test
    void xmlAssinadoPassaNoXsdOficialDoEventoDeCancelamento() throws Exception {
        SchemaFactory fabrica = SchemaFactory.newInstance(XMLConstants.W3C_XML_SCHEMA_NS_URI);
        fabrica.setProperty(XMLConstants.ACCESS_EXTERNAL_DTD, "");
        // Os XSD incluem outros XSD da mesma pasta, por isso so o protocolo file fica liberado
        fabrica.setProperty(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "file");
        Validator validador = fabrica.newSchema(SchemasDeTeste.pasta().resolve("envEventoCancNFe_v1.00.xsd").toFile())
                .newValidator();
        validador.setProperty(XMLConstants.ACCESS_EXTERNAL_DTD, "");
        validador.setProperty(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");

        validador.validate(new DOMSource(ler(assinado)));
    }

    private static XMLSignature unmarshal(Document documento) throws Exception {
        return XMLSignatureFactory.getInstance("DOM").unmarshalXMLSignature(contexto(documento, certificado.x509()));
    }

    private static boolean validar(Document documento, X509Certificate x509) throws Exception {
        DOMValidateContext contexto = contexto(documento, x509);
        return XMLSignatureFactory.getInstance("DOM").unmarshalXMLSignature(contexto).validate(contexto);
    }

    private static DOMValidateContext contexto(Document documento, X509Certificate x509) {
        Element infEvento = (Element) documento.getElementsByTagNameNS("http://www.portalfiscal.inf.br/nfe", "infEvento").item(0);
        infEvento.setIdAttribute("Id", true);
        Element signature = (Element) documento.getElementsByTagNameNS(XMLSignature.XMLNS, "Signature").item(0);
        DOMValidateContext contexto = new DOMValidateContext(x509.getPublicKey(), signature);
        // O leiaute da SEFAZ ainda exige RSA SHA1, que a validacao segura do Java 21 recusa por padrao ja na
        // leitura da assinatura. A assinatura em si nao e afetada. Conferir a assinatura de um retorno da SEFAZ
        // nas proximas fases vai pedir o mesmo ajuste, restrito ao contexto de validacao.
        contexto.setProperty("org.jcp.xml.dsig.secureValidation", Boolean.FALSE);
        return contexto;
    }

    private static X509Certificate certificadoDoKeyInfo(XMLSignature assinatura) {
        for (Object item : assinatura.getKeyInfo().getContent()) {
            if (item instanceof X509Data dados) {
                for (Object conteudo : dados.getContent()) {
                    if (conteudo instanceof X509Certificate x509) {
                        return x509;
                    }
                }
            }
        }
        throw new AssertionError("KeyInfo sem X509Certificate");
    }

    /** Parser endurecido, sem DOCTYPE nem entidade externa, igual ao que o retorno da SEFAZ vai usar. */
    static Document ler(String xml) throws Exception {
        DocumentBuilderFactory fabrica = DocumentBuilderFactory.newInstance();
        fabrica.setNamespaceAware(true);
        fabrica.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        fabrica.setFeature("http://xml.org/sax/features/external-general-entities", false);
        fabrica.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
        fabrica.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
        fabrica.setXIncludeAware(false);
        fabrica.setExpandEntityReferences(false);
        return fabrica.newDocumentBuilder().parse(new InputSource(new StringReader(xml)));
    }
}
