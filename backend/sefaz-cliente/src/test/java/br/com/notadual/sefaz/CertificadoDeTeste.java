package br.com.notadual.sefaz;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.SecureRandom;
import java.security.cert.X509Certificate;
import java.util.HexFormat;
import java.util.concurrent.TimeUnit;

/**
 * Gera em tempo de teste um PKCS12 autoassinado com o keytool do proprio JDK.
 *
 * Nada de certificado real no repositorio. A senha e aleatoria a cada execucao e chega ao keytool por
 * variavel de ambiente, para nao aparecer na linha de comando do processo.
 */
public final class CertificadoDeTeste {

    public static final String TITULAR = "CERTIFICADO DE TESTE NOTADUAL";
    private static final String VARIAVEL_SENHA = "NOTADUAL_TESTE_SENHA_P12";

    private final byte[] pfx;
    private final String senha;
    private final X509Certificate x509;

    private CertificadoDeTeste(byte[] pfx, String senha, X509Certificate x509) {
        this.pfx = pfx;
        this.senha = senha;
        this.x509 = x509;
    }

    public static CertificadoDeTeste gerar(Path pasta) throws Exception {
        byte[] aleatorio = new byte[16];
        new SecureRandom().nextBytes(aleatorio);
        String senha = HexFormat.of().formatHex(aleatorio);
        Path arquivo = pasta.resolve("teste.p12");

        Path keytool = Path.of(System.getProperty("java.home"), "bin", ehWindows() ? "keytool.exe" : "keytool");
        ProcessBuilder pb = new ProcessBuilder(
                keytool.toString(), "-genkeypair",
                "-alias", "notadual-teste",
                "-keyalg", "RSA", "-keysize", "2048", "-sigalg", "SHA256withRSA",
                "-dname", "CN=" + TITULAR + ", OU=Testes, O=NotaDual, C=BR",
                "-validity", "2",
                "-storetype", "PKCS12",
                "-keystore", arquivo.toString(),
                "-storepass:env", VARIAVEL_SENHA,
                "-keypass:env", VARIAVEL_SENHA)
                .redirectErrorStream(true);
        pb.environment().put(VARIAVEL_SENHA, senha);
        Process processo = pb.start();
        String saida = new String(processo.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        if (!processo.waitFor(60, TimeUnit.SECONDS) || processo.exitValue() != 0) {
            throw new IOException("keytool falhou: " + saida);
        }

        byte[] bytes = Files.readAllBytes(arquivo);
        KeyStore ks = KeyStore.getInstance("PKCS12");
        try (InputStream in = Files.newInputStream(arquivo)) {
            ks.load(in, senha.toCharArray());
        }
        X509Certificate x509 = (X509Certificate) ks.getCertificate("notadual-teste");
        return new CertificadoDeTeste(bytes, senha, x509);
    }

    public byte[] pfx() {
        return pfx.clone();
    }

    /** Copia nova a cada chamada, porque quem recebe zera o array. */
    public char[] senha() {
        return senha.toCharArray();
    }

    public X509Certificate x509() {
        return x509;
    }

    private static boolean ehWindows() {
        return System.getProperty("os.name").toLowerCase().contains("win");
    }
}
