package br.com.notadual.sefaz;

import br.com.swconsultoria.certificado.Certificado;
import br.com.swconsultoria.certificado.CertificadoService;
import br.com.swconsultoria.certificado.exception.CertificadoException;

import javax.naming.InvalidNameException;
import javax.naming.ldap.LdapName;
import javax.naming.ldap.Rdn;
import java.security.cert.X509Certificate;
import java.time.Instant;
import java.util.Arrays;
import java.util.Objects;

/**
 * Certificado A1 ja aberto, pronto para assinar e para o TLS mutuo com a SEFAZ.
 *
 * Os outros modulos so enxergam o titular e a validade. O objeto da java-nfe fica restrito a este
 * pacote para que nenhum modulo dependa da biblioteca diretamente.
 */
public final class CertificadoA1 {

    private final Certificado certificado;
    private final String titular;
    private final Instant validade;

    private CertificadoA1(Certificado certificado, X509Certificate x509) {
        this.certificado = certificado;
        this.titular = nomeComum(x509);
        this.validade = x509.getNotAfter().toInstant();
    }

    /**
     * Abre o PFX em memoria.
     *
     * A senha e zerada ao final, com sucesso ou com erro. A java-certificado so aceita a senha como
     * String, que o Java nao deixa apagar, entao a copia em String vive ate o coletor de lixo passar.
     * Por isso a senha nunca deve chegar aqui como String desde a origem.
     *
     * A java-certificado guarda a referencia do array e rele o PFX a cada conexao com a SEFAZ. Por
     * isso o certificado fica com uma copia propria, e quem chamou pode zerar o array dele em seguida.
     *
     * @param pfx bytes do arquivo PFX ou P12, copiados antes de abrir
     * @param senha senha do PFX, zerada antes de o metodo retornar
     * @return certificado aberto
     */
    public static CertificadoA1 carregar(byte[] pfx, char[] senha) {
        Objects.requireNonNull(pfx, "pfx");
        Objects.requireNonNull(senha, "senha");
        try {
            Certificado certificado = CertificadoService.certificadoPfxBytes(pfx.clone(), new String(senha));
            // Sem este modo a biblioteca registra o certificado como protocolo https global da JVM,
            // e duas empresas usando a SEFAZ ao mesmo tempo trocariam de certificado entre si
            certificado.setModoMultithreading(true);
            X509Certificate x509 = CertificadoService.getCertificate(certificado, CertificadoService.getKeyStore(certificado));
            return new CertificadoA1(certificado, x509);
        } catch (CertificadoException e) {
            // A mensagem da biblioteca nao traz a senha, so o motivo, como senha invalida ou arquivo corrompido
            throw new SefazClienteException("Nao foi possivel abrir o certificado A1. " + e.getMessage(), e);
        } finally {
            Arrays.fill(senha, '\0');
        }
    }

    public String titular() {
        return titular;
    }

    public Instant validade() {
        return validade;
    }

    public boolean vencidoEm(Instant instante) {
        return instante.isAfter(validade);
    }

    Certificado certificado() {
        return certificado;
    }

    private static String nomeComum(X509Certificate x509) {
        String dn = x509.getSubjectX500Principal().getName();
        try {
            for (Rdn rdn : new LdapName(dn).getRdns()) {
                if ("CN".equalsIgnoreCase(rdn.getType())) {
                    return rdn.getValue().toString();
                }
            }
        } catch (InvalidNameException e) {
            return dn;
        }
        return dn;
    }

    /**
     * Nunca expor senha, bytes nem documento do titular em log por engano.
     */
    @Override
    public String toString() {
        return "CertificadoA1[titular=" + titular + ", validade=" + validade + "]";
    }
}
